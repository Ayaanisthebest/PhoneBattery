import Foundation
import IOKit

// Private IOKit calls: they add an entry to the power-source table that Apple's Batteries widget reads.
@_silgen_name("IOPSCreatePowerSource") private func IOPSCreatePowerSource(_ out: UnsafeMutablePointer<OpaquePointer?>) -> IOReturn
@_silgen_name("IOPSSetPowerSourceDetails") private func IOPSSetPowerSourceDetails(_ id: OpaquePointer, _ details: CFDictionary) -> IOReturn
@_silgen_name("IOPSReleasePowerSource") private func IOPSReleasePowerSource(_ id: OpaquePointer) -> IOReturn

/// One device's row in the Batteries widget. macOS removes it by itself if the app dies.
final class BatteryEntry {
  private let kind: DeviceKind
  private var source: OpaquePointer?

  init(_ kind: DeviceKind) { self.kind = kind }

  func show(_ status: BatteryStatus, name: String) {
    if source == nil {
      let result = IOPSCreatePowerSource(&source)
      guard result == kIOReturnSuccess else {
        log.error("create failed: \(result)")
        source = nil
        return
      }
    }
    var details: [String: Any] = [
      "Type": "Accessory Source", "Name": name, "Part Identifier": "Single",
      "Accessory Identifier": "phonebattery.\(kind.rawValue)", "Group Identifier": "phonebattery.\(kind.rawValue)",
      "Power Source State": status.pluggedIn ? "AC Power" : "Battery Power",
      "Current Capacity": status.percent, "Max Capacity": 100,
      "Is Present": true, "Is Charging": status.charging, "Is Charged": status.full,
    ]
    switch kind {
    case .phone:
      // The widget has no "iPhone" accessory type. Apple vendor + USB + product 5016 (an iPhone battery case)
      // is what makes it draw an iPhone-shaped icon; any Bluetooth entry gets the generic Bluetooth icon.
      details.merge(["Transport Type": "USB", "Vendor ID": 1452, "Product ID": 5016]) { $1 }
    case .watch:
      details.merge(["Transport Type": "Bluetooth", "Vendor ID": 76, "Accessory Category": "Watch"]) { $1 }
    }
    let result = IOPSSetPowerSourceDetails(source!, details as CFDictionary)
    if result != kIOReturnSuccess { log.error("update failed: \(result)") }
  }

  func hide() {
    if let source { _ = IOPSReleasePowerSource(source) }
    source = nil
  }
}
