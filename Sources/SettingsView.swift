import SwiftUI

struct SettingsView: View {
  @ObservedObject var monitor: Monitor
  @State private var startAtLogin = LoginItem.isEnabled

  var body: some View {
    VStack(spacing: 20) {
      if let phone = monitor.selected {
        BatteryRing(status: monitor.status)
        VStack(spacing: 4) {
          Text(phone.name).font(.title2.weight(.semibold))
          Text(summary).foregroundStyle(.secondary)
        }
      } else if monitor.phones.isEmpty {
        SetupSteps()
      } else {
        Text("Choose your iPhone").font(.title2.weight(.semibold))
      }
      Divider()
      VStack(alignment: .leading, spacing: 12) {
        if monitor.phones.count > 1 || (monitor.selected == nil && !monitor.phones.isEmpty) {
          Picker("iPhone", selection: Binding(get: { monitor.selected }, set: { if let phone = $0 { monitor.select(phone) } })) {
            if monitor.selected == nil { Text("Choose…").tag(Device?.none) }
            ForEach(monitor.phones) { Text($0.name).tag(Device?.some($0)) }
          }
        }
        if let watch = monitor.watch {
          Toggle(isOn: $monitor.showWatch) {
            HStack {
              Label(watch.name, systemImage: "applewatch")
              Spacer()
              if monitor.watchStatus?.charging == true { Image(systemName: "bolt.fill").accessibilityLabel("Charging") }
              Text(monitor.watchStatus.map { "\($0.percent)%" } ?? "–").monospacedDigit()
            }
          }
        }
        Toggle("Start at login", isOn: $startAtLogin)
          .onChange(of: startAtLogin) { _, enabled in LoginItem.set(enabled) }
        Text("To see it on your desktop, Control-click the wallpaper, choose Edit Widgets and add Battery Rings from PhoneBattery, or Apple’s Batteries. You can close this window; PhoneBattery keeps running.")
          .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      HStack {
        Button("Quit PhoneBattery") { NSApp.terminate(nil) }
        Spacer()
        Button("Refresh") { monitor.refresh() }.keyboardShortcut("r")
      }
    }
    .padding(24)
    .frame(width: 360)
  }

  private var summary: String {
    guard let status = monitor.status, let date = monitor.lastReading else { return "Looking for your iPhone…" }
    let state = status.full ? "Fully charged" : status.charging ? "Charging" : "On battery"
    return "\(state) · \(date.formatted(date: .omitted, time: .shortened)) over \(monitor.source)"
  }
}

private struct BatteryRing: View {
  let status: BatteryStatus?

  var body: some View {
    let level = Double(status?.percent ?? 0) / 100
    ZStack {
      Circle().stroke(.quaternary, lineWidth: 10)
      Circle().trim(from: 0, to: level)
        .stroke(level <= 0.2 && status?.charging != true ? .red : .green, style: StrokeStyle(lineWidth: 10, lineCap: .round))
        .rotationEffect(.degrees(-90))
      VStack(spacing: 4) {
        Image(systemName: status?.charging == true ? "bolt.fill" : "iphone").font(.title2)
        Text(status.map { "\($0.percent)%" } ?? "–").font(.title.weight(.semibold).monospacedDigit())
      }
    }
    .frame(width: 130, height: 130)
    .accessibilityElement()
    .accessibilityLabel("iPhone battery")
    .accessibilityValue(status.map { "\($0.percent) percent\($0.charging ? ", charging" : "")" } ?? "Unknown")
  }
}

private struct SetupSteps: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("Connect your iPhone").font(.title2.weight(.semibold))
      Text("1. Plug it into this Mac with a cable.")
      Text("2. Unlock it and tap Trust.")
      Text("3. In Finder, select your iPhone, turn on “Show this iPhone when on Wi-Fi”, then click Apply.")
      Text("It appears here by itself, usually within a minute. After that, you can unplug the cable.").foregroundStyle(.secondary)
      Text("Already done this? If you use a firewall such as Little Snitch, allow PhoneBattery to connect.").foregroundStyle(.secondary)
    }
    .fixedSize(horizontal: false, vertical: true)
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}
