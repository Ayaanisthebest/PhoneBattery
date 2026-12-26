import Foundation

/// The `phonebattery` command: this same program, run through a link with that name.
enum CLI {
  private enum Exit: Int32 { case ok = 0, noReading = 1, usage = 2, notRunning = 3 }

  private static let help = """
    phonebattery: battery level of your iPhone and Apple Watch

    USAGE
      phonebattery [status] [--device iphone|watch] [--json | --field NAME] [--refresh]
      phonebattery start      Start the PhoneBattery app in the background
      phonebattery help       Show this text

    OPTIONS
      --device iphone|watch   Only this device
      --json                  Print JSON
      --field NAME            Print one bare value: percent, state or name (iPhone unless --device is given)
                              state is charging, full or battery
      --refresh               Ask for a new reading first; waits up to 20 seconds
                              Without it you get the last reading, normally under 2 minutes old

    EXIT CODES
      0  success
      1  no recent reading for that device
      2  wrong usage
      3  the PhoneBattery app is not running (run: phonebattery start)
    """

  private static let commands: Set = ["status", "start", "help", "--help", "-h"]

  /// Runs and exits if the program was started as a command; returns if it was opened as an app.
  static func runIfNeeded() {
    var arguments = CommandLine.arguments
    let name = (arguments.removeFirst() as NSString).lastPathComponent
    guard name == "phonebattery" || arguments.first.map(commands.contains) == true else { return }
    let command = arguments.first.map { $0.hasPrefix("--") && $0 != "--help" } == false ? arguments.removeFirst() : "status"
    switch command {
    case "status": status(arguments)
    case "start": arguments.isEmpty ? start() : fail(.usage, "start takes no options", json: false)
    case "help", "--help", "-h": print(help); exit(Exit.ok.rawValue)
    default: fail(.usage, "unknown command: \(command)", json: arguments.contains("--json"))
    }
  }

  private static func status(_ arguments: [String]) -> Never {
    let json = arguments.contains("--json")
    var device: DeviceKind?
    var field: String?
    var refresh = false
    var rest = arguments[...]
    while let option = rest.popFirst() {
      switch option {
      case "--json": break
      case "--refresh": refresh = true
      case "--device":
        guard let value = rest.popFirst().flatMap(DeviceKind.init) else { fail(.usage, "--device needs iphone or watch", json: json) }
        device = value
      case "--field":
        guard let value = rest.popFirst(), ["percent", "state", "name"].contains(value) else {
          fail(.usage, "--field needs percent, state or name", json: json)
        }
        field = value
      default: fail(.usage, "unknown option: \(option)", json: json)
      }
    }
    if json, field != nil { fail(.usage, "use --json or --field, not both", json: json) }
    if field != nil, device == nil { device = .phone }
    guard AppLock.isHeld else { fail(.notRunning, "PhoneBattery is not running. Run: phonebattery start", json: json) }

    let refreshed = refresh ? waitForNewReadings(of: device) : nil
    let readings = StatusFile.read().filter { device == nil || $0.type == device!.rawValue }
    guard !readings.isEmpty else {
      fail(.noReading, "No recent reading from \(device == .watch ? "the Apple Watch" : device == .phone ? "the iPhone" : "any device")", json: json)
    }
    if refreshed == false { warn("no new reading within 20 seconds; showing the last one") }
    if json {
      printJSON(readings, refreshed: refreshed)
    } else if let field {
      let reading = readings[0]
      print(field == "percent" ? "\(reading.percent)" : field == "name" ? reading.name : state(reading))
    } else {
      for reading in readings {
        print("\(reading.type)\t\(reading.percent)%\t\(state(reading))\t\(age(reading))s ago\t\(reading.name)")
      }
    }
    exit(Exit.ok.rawValue)
  }

  private static func state(_ reading: Reading) -> String { reading.full ? "full" : reading.charging ? "charging" : "battery" }
  private static func age(_ reading: Reading) -> Int { max(0, Int(Date().timeIntervalSince(reading.updatedAt))) }

  /// Waits for the requested device, or for every device that already had a reading.
  private static func waitForNewReadings(of device: DeviceKind?) -> Bool {
    let start = Date()
    let wanted = device.map { [$0.rawValue] } ?? StatusFile.read().map(\.type)
    DistributedNotificationCenter.default().postNotificationName(refreshRequest, object: nil, deliverImmediately: true)
    while Date().timeIntervalSince(start) < 20 {
      let fresh = Set(StatusFile.read().filter { $0.updatedAt >= start }.map(\.type))
      if !fresh.isEmpty, fresh.isSuperset(of: wanted) { return true }
      usleep(200_000)
    }
    return false
  }

  private static func start() -> Never {
    if AppLock.isHeld { print("PhoneBattery is already running"); exit(Exit.ok.rawValue) }
    let app = Bundle.main.executableURL!.resolvingSymlinksInPath()
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let open = Process()
    open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    open.arguments = ["-g", app.path, "--args", "--background"]
    try? open.run()
    for _ in 0..<50 {
      usleep(200_000)
      if AppLock.isHeld { print("PhoneBattery started. The first reading can take up to a minute."); exit(Exit.ok.rawValue) }
    }
    fail(.notRunning, "PhoneBattery did not start", json: false)
  }

  private static func printJSON(_ readings: [Reading], refreshed: Bool?) {
    let dates = ISO8601DateFormatter()
    var output: [String: Any] = ["devices": readings.map { reading -> [String: Any] in
      ["type": reading.type, "name": reading.name, "percent": reading.percent, "state": state(reading),
       "charging": reading.charging, "plugged_in": reading.pluggedIn, "full": reading.full, "source": reading.source,
       "charging_is_estimate": reading.chargingIsEstimate, "updated_at": dates.string(from: reading.updatedAt),
       "age_seconds": age(reading)]
    }]
    if let refreshed { output["refreshed"] = refreshed }
    write(output)
  }

  private static func write(_ object: [String: Any]) {
    let data = try! JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    print(String(decoding: data, as: UTF8.self))
  }

  private static func warn(_ message: String) { FileHandle.standardError.write(Data("phonebattery: \(message)\n".utf8)) }

  private static func fail(_ code: Exit, _ message: String, json: Bool) -> Never {
    if json {
      let names: [Exit: String] = [.noReading: "no_reading", .usage: "usage", .notRunning: "app_not_running"]
      write(["error": ["code": names[code]!, "message": message]])
    } else {
      warn(message)
      if code == .usage { warn("run: phonebattery help") }
    }
    exit(code.rawValue)
  }
}
