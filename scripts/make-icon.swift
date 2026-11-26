// Draws the app icon and writes Resources/AppIcon.icns.
// Usage: swift scripts/make-icon.swift   (run from the repo root)
import AppKit

let ink = NSColor(srgbRed: 0x18 / 255, green: 0x18 / 255, blue: 0x1B / 255, alpha: 1)
let muted = NSColor(srgbRed: 0xB4 / 255, green: 0xB4 / 255, blue: 0xBC / 255, alpha: 1)
let blue = NSColor(srgbRed: 0x3B / 255, green: 0x5B / 255, blue: 0xDB / 255, alpha: 1)

/// Draws on a 1024×1024 canvas (origin bottom-left), scaled to `px`.
func render(px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)

    // Tile: macOS icon grid, 824pt squircle-ish rect centered, with a soft shadow.
    let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
    shadow.shadowBlurRadius = 24
    shadow.shadowOffset = NSSize(width: 0, height: -10)
    shadow.set()
    NSColor.white.setFill()
    tilePath.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSColor.black.withAlphaComponent(0.08).setStroke()
    tilePath.lineWidth = 3
    tilePath.stroke()

    // Three note rows: a done one (blue check, faded line) and two open ones.
    let rows: [(y: CGFloat, end: CGFloat, done: Bool)] = [(650, 730, true), (512, 730, false), (374, 620, false)]
    for row in rows {
        let center = NSPoint(x: 318, y: row.y)
        let circle = NSBezierPath(ovalIn: NSRect(x: center.x - 38, y: center.y - 38, width: 76, height: 76))
        if row.done {
            blue.setFill()
            circle.fill()
            let check = NSBezierPath()
            check.move(to: NSPoint(x: center.x - 17, y: center.y + 1))
            check.line(to: NSPoint(x: center.x - 5, y: center.y - 13))
            check.line(to: NSPoint(x: center.x + 18, y: center.y + 14))
            check.lineWidth = 11
            check.lineCapStyle = .round
            check.lineJoinStyle = .round
            NSColor.white.setStroke()
            check.stroke()
        } else {
            circle.lineWidth = 10
            ink.setStroke()
            let inner = NSBezierPath(ovalIn: NSRect(x: center.x - 33, y: center.y - 33, width: 66, height: 66))
            inner.lineWidth = 10
            inner.stroke()
        }
        let line = NSBezierPath()
        line.move(to: NSPoint(x: 402, y: row.y))
        line.line(to: NSPoint(x: row.end, y: row.y))
        line.lineWidth = 34
        line.lineCapStyle = .round
        (row.done ? muted : ink).setStroke()
        line.stroke()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let fm = FileManager.default
let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon.iconset")
try? fm.removeItem(at: iconset)
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try render(px: size).write(to: iconset.appendingPathComponent("icon_\(size)x\(size).png"))
    try render(px: size * 2).write(to: iconset.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
try fm.createDirectory(atPath: "Resources", withIntermediateDirectories: true)
try render(px: 1024).write(to: URL(fileURLWithPath: "Resources/AppIcon-1024.png"))

let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try task.run()
task.waitUntilExit()
print(task.terminationStatus == 0 ? "Wrote Resources/AppIcon.icns" : "iconutil failed")
