import AppKit
// Draws the app icon: two study cards and a tick. Usage: icon <folder.iconset>
let out = CommandLine.arguments[1]
for (name, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128), ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let t = NSAffineTransform(); t.scale(by: CGFloat(px) / 1024); t.concat()
    func rgb(_ h: Int) -> NSColor { NSColor(deviceRed: CGFloat(h >> 16) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1) }
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    NSGradient(starting: rgb(0x0e4a52), ending: rgb(0x1f7a84))!.draw(in: tile, angle: 90)
    func card(_ color: NSColor, _ angle: CGFloat, _ dx: CGFloat, _ dy: CGFloat) {
        NSGraphicsContext.saveGraphicsState()
        let r = NSAffineTransform(); r.translateX(by: 512 + dx, yBy: 512 + dy); r.rotate(byDegrees: angle); r.concat()
        color.setFill(); NSBezierPath(roundedRect: NSRect(x: -235, y: -165, width: 470, height: 330), xRadius: 46, yRadius: 46).fill()
        NSGraphicsContext.restoreGraphicsState()
    }
    card(rgb(0x7accd3), 10, 22, 60); card(.white, -4, -10, -30)
    let tick = NSBezierPath(); tick.move(to: NSPoint(x: 400, y: 478)); tick.line(to: NSPoint(x: 476, y: 404)); tick.line(to: NSPoint(x: 612, y: 556))
    tick.lineWidth = 58; tick.lineCapStyle = .round; tick.lineJoinStyle = .round; rgb(0x0e5a63).setStroke(); tick.stroke()
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/icon_\(name).png"))
}
