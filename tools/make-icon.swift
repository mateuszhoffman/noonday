// swift tools/make-icon.swift <out.png>: draws the 1024 px app icon.
import AppKit
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let body = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
NSGradient(starting: NSColor(white: 0.17, alpha: 1), ending: NSColor(white: 0.08, alpha: 1))!.draw(in: body, angle: -90)
for row in 0..<4 { for col in 0..<4 {
    let today = row == 2 && col == 2
    let r: CGFloat = today ? 78 : 30
    let c = NSPoint(x: 260 + CGFloat(col) * 168, y: 764 - CGFloat(row) * 168)
    NSColor(white: 1, alpha: today ? 1 : (row * 4 + col < 10 ? 0.22 : 0.5)).setFill()
    NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)).fill()
} }
NSGraphicsContext.current!.flushGraphics()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
