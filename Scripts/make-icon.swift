// Draws Resources/AppIcon.icns. Run from the repository root: swift Scripts/make-icon.swift
import AppKit

func draw(_ size: CGFloat) -> Data {
  let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
                             samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
  let scale = NSAffineTransform()
  scale.scale(by: size / 1024)
  scale.concat()
  let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
  NSGradient(starting: NSColor(red: 0.10, green: 0.13, blue: 0.17, alpha: 1), ending: NSColor(red: 0.20, green: 0.25, blue: 0.31, alpha: 1))!.draw(in: tile, angle: 90)
  func ring(_ from: CGFloat, _ to: CGFloat, _ color: NSColor) {
    let path = NSBezierPath()
    path.appendArc(withCenter: NSPoint(x: 512, y: 512), radius: 282, startAngle: from, endAngle: to, clockwise: true)
    path.lineWidth = 62
    path.lineCapStyle = .round
    color.setStroke()
    path.stroke()
  }
  ring(90, -269.9, NSColor(white: 1, alpha: 0.13))
  ring(90, -190, NSColor(red: 0.25, green: 0.86, blue: 0.42, alpha: 1))
  let phone = NSBezierPath(roundedRect: NSRect(x: 412, y: 332, width: 200, height: 360), xRadius: 46, yRadius: 46)
  phone.lineWidth = 30
  NSColor.white.setStroke()
  phone.stroke()
  NSColor.white.setFill()
  NSBezierPath(roundedRect: NSRect(x: 476, y: 634, width: 72, height: 20), xRadius: 10, yRadius: 10).fill()
  NSGraphicsContext.restoreGraphicsState()
  return rep.representation(using: .png, properties: [:])!
}

let set = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: set)
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
  try draw(CGFloat(points)).write(to: set.appendingPathComponent("icon_\(points)x\(points).png"))
  try draw(CGFloat(points * 2)).write(to: set.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}
let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", set.path, "-o", "Resources/AppIcon.icns"]
try task.run()
task.waitUntilExit()
exit(task.terminationStatus)
