import Foundation

let supportFolder = FileManager.default.homeDirectoryForCurrentUser
  .appendingPathComponent("Library/Application Support/PhoneBattery")

/// What the app last read from one device.
struct Reading: Codable {
  var type: String
  var name: String
  var percent: Int
  var charging: Bool
  var pluggedIn: Bool
  var full: Bool
  var source: String
  var chargingIsEstimate: Bool
  var updatedAt: Date

  init(_ kind: DeviceKind, name: String, status: BatteryStatus, source: String, date: Date) {
    type = kind.rawValue
    self.name = name
    percent = status.percent
    charging = status.charging
    pluggedIn = status.pluggedIn
    full = status.full
    self.source = source == "Bluetooth" ? "bluetooth" : "wifi"
    chargingIsEstimate = source == "Bluetooth"
    updatedAt = date
  }
}

/// The running app writes its readings here and the `phonebattery` command reads them.
enum StatusFile {
  private static let url = supportFolder.appendingPathComponent("status.json")

  static func write(_ readings: [Reading]) {
    do {
      try FileManager.default.createDirectory(at: supportFolder, withIntermediateDirectories: true)
      try JSONEncoder().encode(readings).write(to: url, options: .atomic)
      try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    } catch {
      log.error("status file: \(error.localizedDescription, privacy: .public)")
    }
  }

  static func read() -> [Reading] {
    guard let data = try? Data(contentsOf: url) else { return [] }
    return (try? JSONDecoder().decode([Reading].self, from: data)) ?? []
  }

  static func remove() { try? FileManager.default.removeItem(at: url) }
}

/// Held by the running app, so a second copy or the command can tell that it is running.
enum AppLock {
  private static func open() -> Int32 {
    try? FileManager.default.createDirectory(at: supportFolder, withIntermediateDirectories: true)
    return Darwin.open(supportFolder.appendingPathComponent("lock").path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
  }

  /// Keeps the lock until the process ends. Retries, because `isHeld` takes it for an instant.
  static func take() -> Bool {
    let file = open()
    for _ in 0..<5 {
      if flock(file, LOCK_EX | LOCK_NB) == 0 { return true }
      usleep(50_000)
    }
    close(file)
    return false
  }

  static var isHeld: Bool {
    let file = open()
    defer { close(file) }
    return flock(file, LOCK_SH | LOCK_NB) != 0
  }
}
