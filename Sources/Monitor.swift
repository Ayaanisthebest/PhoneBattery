import AppKit
import Combine

/// Wi-Fi gives percentage and charging state. Bluetooth is the fallback and only gives the percentage.
final class Monitor: ObservableObject {
  private let refreshInterval: TimeInterval = 2 * 60
  private let bluetoothAfter: TimeInterval = 5 * 60 - 10
  private let staleAfter: TimeInterval = 20 * 60

  @Published private(set) var phones: [Device] = []
  @Published private(set) var selected: Device?
  @Published private(set) var status: BatteryStatus?
  @Published private(set) var lastReading: Date?
  @Published private(set) var source = ""
  @Published private(set) var watch: Device?
  @Published private(set) var watchStatus: BatteryStatus?
  @Published var showWatch = UserDefaults.standard.object(forKey: "showWatch") as? Bool ?? true {
    didSet {
      UserDefaults.standard.set(showWatch, forKey: "showWatch")
      if showWatch { refreshWatch() } else { watchEntry.hide() }
    }
  }
  private var lastWatchReading = Date.distantPast

  private let entry = BatteryEntry(.phone)
  private let watchEntry = BatteryEntry(.watch)
  private let wifi = WiFiReader()
  private let bluetooth = BluetoothReader()
  private var reading = false
  private var readAgain = false

  init() {
    let defaults = UserDefaults.standard
    if let id = defaults.string(forKey: "phoneID"), let name = defaults.string(forKey: "phoneName") {
      selected = Device(id: id, name: name)
      phones = [selected!]
    }
  }

  func start() {
    wifi.onAttach = { [weak self] kind in kind == .watch ? self?.refreshWatch() : self?.refreshPhone() }
    bluetooth.onReading = { [weak self] percent in self?.bluetoothRead(percent) }
    wifi.start()
    refresh()
    Timer.scheduledTimer(withTimeInterval: refreshInterval, repeats: true) { [weak self] _ in self?.refresh() }
    NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil,
                                                      queue: .main) { [weak self] _ in self?.refresh() }
  }

  func stop() {
    entry.hide()
    watchEntry.hide()
    StatusFile.remove()
  }

  /// Shares the current readings with the `phonebattery` command.
  private func export() {
    var readings: [Reading] = []
    if let selected, let status, let lastReading {
      readings.append(Reading(.phone, name: selected.name, status: status, source: source, date: lastReading))
    }
    if let watch, let watchStatus {
      readings.append(Reading(.watch, name: watch.name, status: watchStatus, source: "Wi-Fi", date: lastWatchReading))
    }
    StatusFile.write(readings)
  }

  func select(_ phone: Device) {
    guard phone.id != selected?.id else { return }
    bluetooth.forgetPhone()
    entry.hide()
    status = nil
    lastReading = nil
    export()
    save(phone)
    refresh()
  }

  private func save(_ phone: Device) {
    if selected != phone { selected = phone }
    UserDefaults.standard.set(phone.id, forKey: "phoneID")
    UserDefaults.standard.set(phone.name, forKey: "phoneName")
  }

  func refresh() {
    refreshPhone()
    refreshWatch()
  }

  /// The watch is only reachable through the iPhone over Wi-Fi, and may miss a round, so its last reading is kept
  /// until it goes stale.
  private func refreshWatch() {
    wifi.read(.watch) { [weak self] found in
      guard let self else { return }
      if let (device, new) = found.first {
        if watch != device { watch = device }
        watchStatus = new
        lastWatchReading = Date()
        log.info("watch: \(new.percent)% charging=\(new.charging) plugged=\(new.pluggedIn) full=\(new.full)")
      } else if Date().timeIntervalSince(lastWatchReading) > staleAfter {
        watchStatus = nil
        watchEntry.hide()
      }
      if showWatch, let watch, let watchStatus { watchEntry.show(watchStatus, name: watch.name) }
      export()
    }
  }

  private func refreshPhone() {
    if reading { readAgain = true; return }
    reading = true
    wifi.read(.phone) { [weak self] found in
      guard let self else { return }
      self.reading = false
      self.handle(found)
      if self.readAgain { self.readAgain = false; self.refreshPhone() }
    }
  }

  private func handle(_ found: [(device: Device, status: BatteryStatus)]) {
    for (phone, _) in found {
      if let index = phones.firstIndex(where: { $0.id == phone.id }) {
        if phones[index] != phone { phones[index] = phone }
      } else {
        phones.append(phone)
      }
    }
    if selected == nil, phones.count == 1 { save(phones[0]) }
    guard let selected else { return }
    if let match = found.first(where: { $0.device.id == selected.id }) {
      save(match.device)
      return update(match.status, from: "Wi-Fi")
    }
    let age = lastReading.map { Date().timeIntervalSince($0) } ?? .infinity
    if age > staleAfter {
      entry.hide()
      status = nil
      export()
    }
    if age > bluetoothAfter { bluetooth.read(phoneNamed: selected.name) }
  }

  private func bluetoothRead(_ percent: Int) {
    // Charging state is not available here, so infer it from which way the level moved.
    var charging = status?.charging ?? false
    if let status, percent != status.percent { charging = percent > status.percent }
    update(BatteryStatus(percent: percent, charging: charging, pluggedIn: charging, full: false), from: "Bluetooth")
  }

  private func update(_ new: BatteryStatus, from source: String) {
    guard let selected else { return }
    status = new
    lastReading = Date()
    self.source = source
    entry.show(new, name: selected.name)
    export()
    log.info("\(source, privacy: .public): \(new.percent)% charging=\(new.charging) plugged=\(new.pluggedIn) full=\(new.full)")
  }
}
