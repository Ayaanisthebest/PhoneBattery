import Foundation

struct PhoneStatus {
  var percent: Int
  var charging: Bool
  var pluggedIn: Bool
  var full: Bool
}

struct Phone: Identifiable, Hashable {
  let id: String
  var name: String
}

// Reads the battery through Apple's private MobileDevice framework, the way Finder does.
// Only talks to a phone this Mac already trusts, and never starts pairing.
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

  private let queue = DispatchQueue(label: "local.phonebattery.wifi")
  private let timeout: TimeInterval = 15
  private var devices: [CFTypeRef] = []
  private var busy = false
  private var subscription: OpaquePointer?
  var onAttach: () -> Void = {}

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
    devices.removeAll { CFEqual($0, device) }
    // 1 = attached. Interfaces: 1 = USB, 2 = Wi-Fi; anything else is a device relayed by the phone.
    guard message == 1, let kind = interface?(device), kind == 1 || kind == 2 else { return }
    devices.append(device)
    onAttach()
  }

  /// Reports every trusted iPhone that answers. If they take too long it reports none, so Bluetooth can take
  /// over, and reports again if an answer still arrives.
  func read(completion: @escaping ([(phone: Phone, status: PhoneStatus)]) -> Void) {
    guard !busy else { return completion([]) }
    busy = true
    let candidates = devices
    var answered = false
    queue.async {
      let found = candidates.compactMap(self.reading)
      DispatchQueue.main.async {
        self.busy = false
        if !answered || !found.isEmpty { completion(found) }
        answered = true
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + timeout) {
      guard !answered else { return }
      answered = true
      log.info("wifi: no answer")
      completion([])
    }
  }

  private func reading(from device: CFTypeRef) -> (phone: Phone, status: PhoneStatus)? {
    guard let connect, let disconnect, let isPaired, let validate, let startSession, let stopSession, let copyValue,
          connect(device) == 0 else { return nil }
    defer { _ = disconnect(device) }
    guard isPaired(device) == 1, validate(device) == 0, startSession(device) == 0 else { return nil }
    defer { _ = stopSession(device) }
    func value(_ domain: String?, _ key: String) -> Any? {
      copyValue(device, domain as CFString?, key as CFString)?.takeRetainedValue()
    }
    guard let model = value(nil, "ProductType") as? String, model.hasPrefix("iPhone"),
          let id = value(nil, "UniqueDeviceID") as? String,
          let name = value(nil, "DeviceName") as? String else { return nil }
    let battery = "com.apple.mobile.battery"
    guard let percent = value(battery, "BatteryCurrentCapacity") as? Int else { return nil }
    let status = PhoneStatus(percent: percent,
                             charging: value(battery, "BatteryIsCharging") as? Bool ?? false,
                             pluggedIn: value(battery, "ExternalConnected") as? Bool ?? false,
                             full: value(battery, "FullyCharged") as? Bool ?? false)
    return (Phone(id: id, name: name), status)
  }
}
