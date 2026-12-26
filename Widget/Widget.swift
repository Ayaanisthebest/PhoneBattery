import SwiftUI
import WidgetKit

struct Entry: TimelineEntry {
  let date: Date
  let batteries: [Battery]
}

struct Provider: TimelineProvider {
  func placeholder(in context: Context) -> Entry { Entry(date: .now, batteries: []) }

  func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
    completion(Entry(date: .now, batteries: Battery.all()))
  }

  // The app reloads the widget when a battery changes; this is only the fallback.
  func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
    completion(Timeline(entries: [Entry(date: .now, batteries: Battery.all())], policy: .after(.now + 15 * 60)))
  }
}

struct WidgetView: View {
  let entry: Entry
  @Environment(\.widgetFamily) private var family
  @Environment(\.widgetRenderingMode) private var mode
  @Environment(\.colorScheme) private var scheme
  @Environment(\.displayScale) private var scale

  var body: some View {
    let layout: RingLayout = family == .systemLarge ? .large : .medium(for: entry.batteries.count)
    GeometryReader { space in
      if mode == .fullColor {
        RingGrid(batteries: entry.batteries, layout: layout, colors: scheme == .dark ? .dark : .light)
      } else if #available(macOS 15.0, *), let image = whiteImage(layout, size: space.size) {
        // macOS recolours a widget's shapes and text in this mode, which turns them gray. Images can opt out.
        Image(decorative: image, scale: max(scale, 2)).widgetAccentedRenderingMode(.fullColor)
          .accessibilityLabel(entry.batteries.map { "\($0.name) \($0.percent) percent\($0.charging ? ", charging" : "")" }.joined(separator: ", "))
      } else {
        RingGrid(batteries: entry.batteries, layout: layout, colors: .unfiltered)
      }
    }
    .containerBackground(.background, for: .widget)
  }

  @MainActor private func whiteImage(_ layout: RingLayout, size: CGSize) -> CGImage? {
    let renderer = ImageRenderer(content: RingGrid(batteries: entry.batteries, layout: layout, colors: .unfiltered)
      .frame(width: size.width, height: size.height))
    renderer.scale = max(scale, 2)
    return renderer.cgImage
  }
}

@main
struct PhoneBatteryWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "PhoneBatteryRings", provider: Provider()) { WidgetView(entry: $0) }
      .configurationDisplayName("Battery Rings")
      .description("Your Mac, iPhone, Apple Watch and accessories.")
      .supportedFamilies([.systemLarge, .systemMedium])
      .contentMarginsDisabled()
  }
}
