import AppKit
import IOKit.ps

@_silgen_name("IOPSCopyPowerSourcesByType") private func IOPSCopyPowerSourcesByType(_ type: Int32) -> Unmanaged<CFTypeRef>?

/// One battery in the system's power-source list: this Mac, its accessories, and what PhoneBattery adds.
struct Battery: Equatable, Identifiable {
  var id: String
  var name: String
  var percent: Int
  var charging: Bool
  var symbol: String

  static func all() -> [Battery] {
    guard let blob = IOPSCopyPowerSourcesByType(0)?.takeRetainedValue(),  // 0 = every kind
          let sources = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return [] }
    let details = sources.compactMap { IOPSGetPowerSourceDescription(blob, $0)?.takeUnretainedValue() as? [String: Any] }
    return merged(details.filter { $0["Is Present"] as? Bool ?? true })
  }

  /// Left and right earbuds share a ring while their levels match, like in Apple's widget.
  private static func merged(_ details: [[String: Any]]) -> [Battery] {
    func part(_ detail: [String: Any]) -> String { detail["Part Identifier"] as? String ?? "Single" }
    func group(_ detail: [String: Any]) -> String? { detail["Group Identifier"] as? String }
    func battery(_ detail: [String: Any], suffix: String = "") -> Battery? {
      guard let level = detail["Current Capacity"] as? Int, let full = detail["Max Capacity"] as? Int, full > 0 else { return nil }
      let name = detail["Name"] as? String ?? ""
      return Battery(id: (group(detail) ?? name) + suffix, name: name, percent: min(100, level * 100 / full),
                     charging: detail["Is Charging"] as? Bool == true || detail["Power Source State"] as? String == "AC Power",
                     symbol: symbol(for: detail, part: suffix))
    }
    var result: [Battery] = []
    for detail in details {
      switch part(detail) {
      case "Left", "Right":
        let other = part(detail) == "Left" ? "Right" : "Left"
        let twin = details.first { part($0) == other && group($0) != nil && group($0) == group(detail) }
        let same = twin.map { $0["Current Capacity"] as? Int == detail["Current Capacity"] as? Int } ?? false
        if same, part(detail) == "Right" { continue }
        if let battery = battery(detail, suffix: same ? "" : ".\(part(detail).lowercased())") { result.append(battery) }
      case "Case":
        if let battery = battery(detail, suffix: ".case") { result.append(battery) }
      default:
        if let battery = battery(detail) { result.append(battery) }
      }
    }
    return result
  }

  private static func symbol(for detail: [String: Any], part: String) -> String {
    if detail["Group Identifier"] as? String == "phonebattery.iphone" { return available("iphone.smartbatterycase.gen2", "iphone") }  // the icon Apple's widget shows
    let base = baseSymbol(for: detail)
    if part == ".case" { return available(base + ".chargingcase.wireless.fill", base + ".chargingcase.fill", "airpods.chargingcase.fill") }
    return part.isEmpty ? available(base) : available(base + part, base)
  }

  private static func baseSymbol(for detail: [String: Any]) -> String {
    if detail["Type"] as? String == "InternalBattery" { return "macbook.gen2" }
    if let vendor = detail["Vendor ID"] as? Int, vendor == 76 || vendor == 1452,
       let product = detail["Product ID"] as? Int, let symbol = appleProducts[product] { return symbol }
    switch detail["Accessory Category"] as? String {
    case "Speaker": return "hifispeaker.fill"
    case "Headset", "Headphone": return "headphones"
    case "Watch": return "applewatch"
    case "Battery Case": return "iphone.smartbatterycase.gen2"
    case "Keyboard": return "keyboard.fill"
    case "Trackpad": return "rectangle.and.hand.point.up.left.fill"
    case "Pencil": return "applepencil"
    case "Game Controller": return "gamecontroller.fill"
    case "Mouse": return "computermouse.fill"
    case "UPS": return "powerplug.fill"
    default: return "battery.100"
    }
  }

  private static let appleProducts: [Int: String] = [
    0x0266: "appletvremote.gen3.fill", 0x026D: "appletvremote.gen4.fill", 0x0269: "magicmouse.fill", 0x030D: "magicmouse.fill",
    0x0452: "applepencil", 0x2002: "airpods", 0x200F: "airpods", 0x2013: "airpods.gen3", 0x2019: "airpods.gen4",
    0x201B: "airpods.gen4", 0x201E: "airpods.gen4", 0x2020: "airpods.gen4", 0x2030: "airpods.gen4", 0x2036: "airpods.gen4",
    0x200E: "airpods.pro", 0x2014: "airpods.pro", 0x2024: "airpods.pro", 0x2027: "airpods.pro",
    0x200A: "airpodsmax", 0x201F: "airpodsmax", 0x202D: "airpodsmax",
    0x2003: "beats.powerbeats3", 0x2005: "beats.earphones", 0x2010: "beats.earphones", 0x2006: "beats.headphones",
    0x2009: "beats.headphones", 0x200C: "beats.headphones", 0x2017: "beats.headphones", 0x2025: "beats.headphones",
    0x2038: "beats.headphones", 0x200B: "beats.powerbeatspro", 0x200D: "beats.powerbeats", 0x2011: "beats.studiobuds",
    0x2016: "beats.studiobuds", 0x2012: "beats.fit.pro", 0x202F: "beats.fit.pro",
  ]

  private static func available(_ names: String...) -> String {
    names.first { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil } ?? "battery.100"
  }
}
