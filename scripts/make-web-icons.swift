// Renders the phone dashboard's Home Screen icons: swift scripts/make-web-icons.swift web
import AppKit

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "web"
for size in [180, 512] {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor(srgbRed: 0.055, green: 0.059, blue: 0.067, alpha: 1).setFill()
    NSRect(x: 0, y: 0, width: s, height: s).fill()

    let center = NSPoint(x: s / 2, y: s / 2)
    let lineWidth = s * 0.085
    let radius = s * 0.30
    let track = NSBezierPath()
    track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
    track.lineWidth = lineWidth
    NSColor(white: 1, alpha: 0.13).setStroke()
    track.stroke()

    let arc = NSBezierPath()
    arc.appendArc(withCenter: center, radius: radius, startAngle: 90, endAngle: 90 - 0.72 * 360, clockwise: true)
    arc.lineWidth = lineWidth
    arc.lineCapStyle = .round
    NSColor(srgbRed: 0.32, green: 0.90, blue: 0.60, alpha: 1).setStroke()
    arc.stroke()

    let font = NSFont.systemFont(ofSize: s * 0.30, weight: .heavy)
    let text = NSAttributedString(string: "H", attributes: [.font: font, .foregroundColor: NSColor.white])
    let textSize = text.size()
    text.draw(at: NSPoint(x: center.x - textSize.width / 2, y: center.y - textSize.height / 2))
    NSGraphicsContext.restoreGraphicsState()

    let url = URL(fileURLWithPath: outDir).appendingPathComponent("icon-\(size).png")
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
    print(url.path)
}
