import AppKit
import Combine

/// Wi-Fi gives percentage and charging state. Bluetooth is the fallback and only gives the percentage.
final class Monitor: ObservableObject {
  private let refreshInterval: TimeInterval = 2 * 60
  private let bluetoothAfter: TimeInterval = 5 * 60 - 10
  private let staleAfter: TimeInterval = 20 * 60

  @Published private(set) var phones: [Phone] = []
  @Published private(set) var selected: Phone?
  @Published private(set) var status: PhoneStatus?
  @Published private(set) var lastReading: Date?
  @Published private(set) var source = ""

  private let entry = BatteryEntry()
  private let wifi = WiFiReader()
  private let bluetooth = BluetoothReader()
  private var reading = false
  private var readAgain = false

  init() {
    let defaults = UserDefaults.standard
    if let id = defaults.string(forKey: "phoneID"), let name = defaults.string(forKey: "phoneName") {
      selected = Phone(id: id, name: name)
      phones = [selected!]
    }
  }

  func start() {
    wifi.onAttach = { [weak self] in self?.refresh() }
    bluetooth.onReading = { [weak self] percent in self?.bluetoothRead(percent) }
    wifi.start()
    refresh()
    Timer.scheduledTimer(withTimeInterval: refreshInterval, repeats: true) { [weak self] _ in self?.refresh() }
    NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil,
                                                      queue: .main) { [weak self] _ in self?.refresh() }
  }

  func stop() { entry.hide() }

  func select(_ phone: Phone) {
    guard phone.id != selected?.id else { return }
    bluetooth.forgetPhone()
    entry.hide()
    status = nil
    lastReading = nil
    save(phone)
    refresh()
  }

  private func save(_ phone: Phone) {
    if selected != phone { selected = phone }
    UserDefaults.standard.set(phone.id, forKey: "phoneID")
    UserDefaults.standard.set(phone.name, forKey: "phoneName")
  }

  func refresh() {
    if reading { readAgain = true; return }
    reading = true
    wifi.read { [weak self] found in
      guard let self else { return }
      self.reading = false
      self.handle(found)
      if self.readAgain { self.readAgain = false; self.refresh() }
    }
  }

  private func handle(_ found: [(phone: Phone, status: PhoneStatus)]) {
    for (phone, _) in found {
      if let index = phones.firstIndex(where: { $0.id == phone.id }) {
        if phones[index] != phone { phones[index] = phone }
      } else {
        phones.append(phone)
      }
    }
    if selected == nil, phones.count == 1 { save(phones[0]) }
    guard let selected else { return }
    if let match = found.first(where: { $0.phone.id == selected.id }) {
      save(match.phone)
      return update(match.status, from: "Wi-Fi")
    }
    let age = lastReading.map { Date().timeIntervalSince($0) } ?? .infinity
    if age > staleAfter {
      entry.hide()
      status = nil
    }
    if age > bluetoothAfter { bluetooth.read(phoneNamed: selected.name) }
  }

  private func bluetoothRead(_ percent: Int) {
    // Charging state is not available here, so infer it from which way the level moved.
    var charging = status?.charging ?? false
    if let status, percent != status.percent { charging = percent > status.percent }
    update(PhoneStatus(percent: percent, charging: charging, pluggedIn: charging, full: false), from: "Bluetooth")
  }

  private func update(_ new: PhoneStatus, from source: String) {
    guard let selected else { return }
    status = new
    lastReading = Date()
    self.source = source
    entry.show(new, name: selected.name)
    log.info("\(source, privacy: .public): \(new.percent)% charging=\(new.charging) plugged=\(new.pluggedIn) full=\(new.full)")
  }
}
