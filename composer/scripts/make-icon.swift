// Renders the app icon: dark squircle, soft composer card, accent send arrow.
import AppKit
let out = CommandLine.arguments[1]
func render(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let inset = s * 0.1
    let body = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let squircle = NSBezierPath(roundedRect: body, xRadius: s * 0.18, yRadius: s * 0.18)
    NSGradient(starting: NSColor(srgbRed: 0.16, green: 0.16, blue: 0.19, alpha: 1),
               ending: NSColor(srgbRed: 0.09, green: 0.09, blue: 0.11, alpha: 1))!.draw(in: squircle, angle: -90)
    NSColor(white: 1, alpha: 0.08).setStroke(); squircle.lineWidth = s * 0.006; squircle.stroke()
    let card = NSRect(x: body.minX + s * 0.11, y: body.minY + s * 0.2, width: body.width - s * 0.22, height: s * 0.34)
    let cardPath = NSBezierPath(roundedRect: card, xRadius: s * 0.06, yRadius: s * 0.06)
    NSColor(srgbRed: 0.15, green: 0.15, blue: 0.17, alpha: 1).setFill(); cardPath.fill()
    NSColor(srgbRed: 0.27, green: 0.27, blue: 0.31, alpha: 1).setStroke(); cardPath.lineWidth = s * 0.008; cardPath.stroke()
    for (i, w) in [0.42, 0.28].enumerated() {
        let line = NSRect(x: card.minX + s * 0.06, y: card.maxY - s * (0.09 + 0.07 * CGFloat(i)), width: card.width * w, height: s * 0.028)
        NSColor(white: 1, alpha: 0.22 - 0.08 * CGFloat(i)).setFill()
        NSBezierPath(roundedRect: line, xRadius: s * 0.014, yRadius: s * 0.014).fill()
    }
    let btn = NSRect(x: card.maxX - s * 0.16, y: card.minY + s * 0.05, width: s * 0.11, height: s * 0.11)
    NSColor(srgbRed: 0.85, green: 0.47, blue: 0.34, alpha: 1).setFill()
    NSBezierPath(roundedRect: btn, xRadius: s * 0.03, yRadius: s * 0.03).fill()
    let arrow = NSBezierPath(); arrow.lineWidth = s * 0.014; arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round
    arrow.move(to: NSPoint(x: btn.midX, y: btn.minY + btn.height * 0.26)); arrow.line(to: NSPoint(x: btn.midX, y: btn.maxY - btn.height * 0.24))
    arrow.move(to: NSPoint(x: btn.midX - btn.width * 0.22, y: btn.maxY - btn.height * 0.45)); arrow.line(to: NSPoint(x: btn.midX, y: btn.maxY - btn.height * 0.24))
    arrow.line(to: NSPoint(x: btn.midX + btn.width * 0.22, y: btn.maxY - btn.height * 0.45))
    NSColor(srgbRed: 0.1, green: 0.1, blue: 0.12, alpha: 1).setStroke(); arrow.stroke()
    let star = NSBezierPath(ovalIn: NSRect(x: s / 2 - s * 0.045, y: body.maxY - s * 0.24, width: s * 0.09, height: s * 0.09))
    NSColor(srgbRed: 0.8, green: 0.65, blue: 0.97, alpha: 0.9).setFill(); star.fill()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try! render(size).write(to: URL(fileURLWithPath: "\(out)/icon_\(size)x\(size).png"))
    try! render(size * 2).write(to: URL(fileURLWithPath: "\(out)/icon_\(size)x\(size)@2x.png"))
}
