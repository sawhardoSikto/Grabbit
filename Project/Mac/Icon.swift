import AppKit
import Foundation

// Build the Dock icon at all standard 1x and 2x sizes.
let output = URL(fileURLWithPath: CommandLine.arguments[1])
for points in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let width = points * scale
    let bmp = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: width, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: bmp)!
    NSGraphicsContext.current = context
    let c = context.cgContext
    c.scaleBy(x: CGFloat(width) / 1024, y: CGFloat(width) / 1024)
    let base = NSBezierPath(
      roundedRect: NSRect(x: 92, y: 92, width: 840, height: 840), xRadius: 186, yRadius: 186)
    c.saveGState()
    c.setShadow(
      offset: CGSize(width: 0, height: -18), blur: 28,
      color: NSColor.black.withAlphaComponent(0.38).cgColor)
    NSColor.black.setFill()
    base.fill()
    c.restoreGState()
    let red = NSColor(srgbRed: 0.33, green: 0.19, blue: 0.12, alpha: 1)
    let brown = NSColor(srgbRed: 0.105, green: 0.067, blue: 0.048, alpha: 1)
    NSGradient(starting: red, ending: brown)?.draw(in: base, angle: -65)
    let orange = NSColor(srgbRed: 1, green: 0.56, blue: 0.29, alpha: 1)
    let gold = NSColor(srgbRed: 1, green: 0.77, blue: 0.52, alpha: 1)
    let arc = NSBezierPath()
    arc.appendArc(withCenter: NSPoint(x: 512, y: 508), radius: 256, startAngle: 190, endAngle: 350)
    arc.lineWidth = 89
    arc.lineCapStyle = .round
    orange.setStroke()
    arc.stroke()
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 512, y: 790))
    arrow.line(to: NSPoint(x: 512, y: 456))
    arrow.move(to: NSPoint(x: 393, y: 577))
    arrow.line(to: NSPoint(x: 512, y: 455))
    arrow.line(to: NSPoint(x: 631, y: 577))
    arrow.lineWidth = 81
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    gold.setStroke()
    arrow.stroke()
    orange.setFill()
    for (x, y, r) in [(241, 546, 34), (280, 664, 27), (354, 749, 20)] {
      NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: r * 2, height: r * 2)).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    let suffix = scale == 2 ? "@2x" : ""
    let file = "icon_\(points)x\(points)\(suffix).png"
    try bmp.representation(using: .png, properties: [:])!.write(
      to: output.appendingPathComponent(file))
  }
}
