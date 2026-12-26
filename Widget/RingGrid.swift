import SwiftUI

struct RingLayout {
  var columns: Int
  var rows: Int
  var diameter: CGFloat
  var spacing: CGFloat
  var fontSize: CGFloat

  /// Measured from Apple's medium Batteries widget.
  private static let mediumOneRow = RingLayout(columns: 4, rows: 1, diameter: 64, spacing: 16.5, fontSize: 17)
  private static let mediumTwoRows = RingLayout(columns: 4, rows: 2, diameter: 47, spacing: 3, fontSize: 13)
  /// 4 rings like Apple's, or 8 smaller ones as soon as there is a 5th device.
  static func medium(for count: Int) -> RingLayout { count > 4 ? mediumTwoRows : mediumOneRow }
  static let large = RingLayout(columns: 3, rows: 3, diameter: 72, spacing: 7, fontSize: 17)
}

struct RingColors {
  var ring: Color
  var low: Color
  var track: Color
  var icon: Color
  var iconFill: Color

  static let light = RingColors(ring: .green, low: .red, track: .black.opacity(0.125), icon: .black.opacity(0.85), iconFill: .black.opacity(0.22))

  /// macOS shows this version on the desktop through a filter that removes colour, dulls green to gray, and makes
  /// faint white darker than the background. These come out of it matching Apple's widget.
  static let dark = RingColors(ring: .white, low: .white, track: .white.opacity(0.5), icon: .white.opacity(0.9), iconFill: .white.opacity(0.53))

  /// Apple's own values, for when nothing filters them.
  static let unfiltered = RingColors(ring: .white, low: .white, track: .white.opacity(0.125), icon: .white.opacity(0.86), iconFill: .white.opacity(0.22))
}

/// Rings in the style of Apple's Batteries widget.
struct RingGrid: View {
  let batteries: [Battery]
  let layout: RingLayout
  let colors: RingColors

  var body: some View {
    VStack(spacing: 0) {
      ForEach(0..<layout.rows, id: \.self) { row in
        HStack(spacing: 0) {
          ForEach(0..<layout.columns, id: \.self) { column in
            let index = row * layout.columns + column
            let battery = index < batteries.count ? batteries[index] : nil
            VStack(spacing: layout.spacing) {
              Ring(battery: battery, diameter: layout.diameter, colors: colors)
              Text(battery.map { "\($0.percent)%" } ?? " ").font(.system(size: layout.fontSize)).lineLimit(1)
                .foregroundStyle(colors.icon)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(battery?.name ?? "")
            .accessibilityValue(battery.map { "\($0.percent) percent\($0.charging ? ", charging" : "")" } ?? "")
            .accessibilityHidden(battery == nil)
          }
        }
      }
    }
    .padding(.horizontal, 10.5)
    .padding(.vertical, layout.rows > 1 ? 6 : 0)
  }
}

private struct Ring: View {
  let battery: Battery?
  let diameter: CGFloat
  let colors: RingColors

  private var line: CGFloat { diameter * 6 / 64 }

  var body: some View {
    ZStack {
      ZStack {
        Circle().stroke(colors.track, lineWidth: line)
        if let battery {
          Circle().trim(from: 0, to: CGFloat(battery.percent) / 100)
            .stroke(tint(battery), style: StrokeStyle(lineWidth: line, lineCap: .round))
            .rotationEffect(.degrees(-90))
        }
      }
      .padding(line / 2)
      .mask {
        // Leaves a gap around the charging bolt.
        ZStack {
          Rectangle()
          if battery?.charging == true { bolt(weight: 14).blendMode(.destinationOut) }
        }
        .compositingGroup()
      }
      if let battery {
        if battery.charging { bolt(weight: 0).foregroundStyle(tint(battery)) }
        Image(systemName: battery.symbol)
          .symbolRenderingMode(.palette)
          .foregroundStyle(colors.icon, colors.iconFill, colors.iconFill)
          .font(.system(size: diameter * 0.375, weight: .light))
          .frame(width: diameter * 0.62, height: diameter * 0.62)
      }
    }
    .frame(width: diameter, height: diameter)
  }

  private func tint(_ battery: Battery) -> Color { battery.percent <= 20 && !battery.charging ? colors.low : colors.ring }

  /// `weight` widens the bolt's outline, in 64ths of the ring.
  private func bolt(weight: CGFloat) -> some View {
    let unit = diameter / 64
    return Bolt().stroke(style: StrokeStyle(lineWidth: max(weight / 2, 1.4) * unit, lineJoin: .round))
      .overlay(Bolt().fill())
      .frame(width: 8.2 * unit, height: 13.6 * unit)
      .offset(y: -(diameter - line) / 2)
  }
}

private struct Bolt: Shape {
  func path(in r: CGRect) -> Path {
    var path = Path()
    path.addLines([(0.72, 0), (0, 0.56), (0.45, 0.56), (0.28, 1), (1, 0.44), (0.55, 0.44)]
      .map { CGPoint(x: r.minX + $0.0 * r.width, y: r.minY + $0.1 * r.height) })
    path.closeSubpath()
    return path
  }
}
