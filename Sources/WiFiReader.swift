import Foundation

struct BatteryStatus {
  var percent: Int
  var charging: Bool
  var pluggedIn: Bool
  var full: Bool
}

enum DeviceKind: String {
  case phone = "iphone"
  case watch = "watch"
}

struct Device: Identifiable, Hashable {
  let id: String
  var name: String
}

// Reads the battery through Apple's private MobileDevice framework, the way Finder does.
// Only talks to devices this Mac already trusts, and never starts pairing. The watch is reached through the iPhone.
final class WiFiReader {
  private typealias Call = @convention(c) (CFTypeRef) -> Int32
  private typealias CopyValue = @convention(c) (CFTypeRef, CFString?, CFString) -> Unmanaged<CFTypeRef>?
  private typealias Callback = @convention(c) (UnsafeRawPointer?, UnsafeMutableRawPointer?) -> Void
  private typealias Subscribe = @convention(c) (Callback, UInt32, UInt32, UnsafeMutableRawPointer?,
                                                UnsafeMutablePointer<OpaquePointer?>, CFDictionary) -> Int32

  private static let library = dlopen("/System/Library/PrivateFrameworks/MobileDevice.framework/MobileDevice", RTLD_NOW)
    ?? dlopen("/Library/Apple/System/Library/PrivateFrameworks/MobileDevice.framework/MobileDevice", RTLD_NOW)
  private static func function<T>(_ name: String, _: T.Type) -> T? {
    guard let library, let symbol = dlsym(library, name) else { return nil }
    return unsafeBitCast(symbol, to: T.self)
  }

  private let connect = function("AMDeviceConnect", Call.self)
  private let disconnect = function("AMDeviceDisconnect", Call.self)
  private let isPaired = function("AMDeviceIsPaired", Call.self)
  private let validate = function("AMDeviceValidatePairing", Call.self)
  private let startSession = function("AMDeviceStartSession", Call.self)
  private let stopSession = function("AMDeviceStopSession", Call.self)
  private let interface = function("AMDeviceGetInterfaceType", Call.self)
  private let copyValue = function("AMDeviceCopyValue", CopyValue.self)

  /// Each kind has its own queue, so a slow watch never holds up the iPhone.
  private final class Channel {
    let kind: DeviceKind
    let queue: DispatchQueue
    var devices: [CFTypeRef] = []
    var busy = false
    init(_ kind: DeviceKind) {
      self.kind = kind
      queue = DispatchQueue(label: "PhoneBattery.\(kind.rawValue)")
    }
  }

  private let timeout: TimeInterval = 15
  private let channels: [DeviceKind: Channel] = [.phone: Channel(.phone), .watch: Channel(.watch)]
  private var subscription: OpaquePointer?
  var onAttach: (DeviceKind) -> Void = { _ in }

  /// MobileDevice makes blocking network calls on the thread that subscribes, for over a minute if the phone
  /// is out of reach. It gets a thread of its own so the window never waits for it.
  func start() {
    let thread = Thread { [self] in
      subscribe()
      while true { RunLoop.current.run(mode: .default, before: .distantFuture) }
    }
    thread.name = "MobileDevice"
    thread.start()
  }

  private func subscribe() {
    guard let subscribe = Self.function("AMDeviceNotificationSubscribeWithOptions", Subscribe.self) else {
      log.error("MobileDevice unavailable; using Bluetooth only")
      return
    }
    let options = ["NotificationOptionSearchForPairedDevices": true] as CFDictionary
    let context = Unmanaged.passUnretained(self).toOpaque()
    let result = subscribe({ info, context in
      guard let info, let context,
            let device = info.load(as: Unmanaged<CFTypeRef>?.self)?.takeUnretainedValue() else { return }
      let message = info.load(fromByteOffset: MemoryLayout<UnsafeRawPointer>.size, as: UInt32.self)
      let reader = Unmanaged<WiFiReader>.fromOpaque(context).takeUnretainedValue()
      DispatchQueue.main.async { reader.deviceChanged(device, message: message) }
    }, 0, 0, context, &subscription, options)
    if result != 0 { log.error("device subscription failed: \(result)") }
  }

  private func deviceChanged(_ device: CFTypeRef, message: UInt32) {
    for channel in channels.values { channel.devices.removeAll { CFEqual($0, device) } }
    // 1 = attached. Interfaces: 1 = USB, 2 = Wi-Fi, 3 = a watch relayed by its iPhone.
    guard message == 1, let interface = interface?(device), (1...3).contains(interface) else { return }
    let kind: DeviceKind = interface == 3 ? .watch : .phone
    channels[kind]!.devices.append(device)
    onAttach(kind)
  }

  /// Reports every trusted device of this kind that answers. If they take too long it reports none, so Bluetooth
  /// can take over, and reports again if an answer still arrives.
  func read(_ kind: DeviceKind, completion: @escaping ([(device: Device, status: BatteryStatus)]) -> Void) {
    let channel = channels[kind]!
    guard !channel.busy else { return completion([]) }
    channel.busy = true
    let candidates = channel.devices
    var answered = false
    channel.queue.async {
      let found = candidates.compactMap { self.reading(from: $0, kind: kind) }
      DispatchQueue.main.async {
        channel.busy = false
        if !answered || !found.isEmpty { completion(found) }
        answered = true
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + timeout) {
      guard !answered else { return }
      answered = true
      log.info("\(kind.rawValue, privacy: .public): no answer over Wi-Fi")
      completion([])
    }
  }

  private func reading(from device: CFTypeRef, kind: DeviceKind) -> (device: Device, status: BatteryStatus)? {
    guard let connect, let disconnect, let isPaired, let validate, let startSession, let stopSession, let copyValue,
          connect(device) == 0 else { return nil }
    defer { _ = disconnect(device) }
    guard isPaired(device) == 1, validate(device) == 0, startSession(device) == 0 else { return nil }
    defer { _ = stopSession(device) }
    func value(_ domain: String?, _ key: String) -> Any? {
      copyValue(device, domain as CFString?, key as CFString)?.takeRetainedValue()
    }
    guard let model = value(nil, "ProductType") as? String, model.hasPrefix(kind == .watch ? "Watch" : "iPhone"),
          let id = value(nil, "UniqueDeviceID") as? String,
          let name = value(nil, "DeviceName") as? String else { return nil }
    let battery = "com.apple.mobile.battery"
    guard let percent = value(battery, "BatteryCurrentCapacity") as? Int else { return nil }
    let status = BatteryStatus(percent: percent,
                             charging: value(battery, "BatteryIsCharging") as? Bool ?? false,
                             pluggedIn: value(battery, "ExternalConnected") as? Bool ?? false,
                             full: value(battery, "FullyCharged") as? Bool ?? false)
    return (Device(id: id, name: name), status)
  }
}
