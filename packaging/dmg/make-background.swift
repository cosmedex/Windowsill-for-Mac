// Draws the DMG window's background: a calm gradient, a few faint snowflakes, the instruction,
// and an arrow from the app to Applications. Drawn with AppKit so it uses the system font.
//
// Usage: swift make-background.swift <output.png> <scale>
// Layout must match settings.py (window 600×380, icons centred at (160, 200) and (440, 200)).

import AppKit

let arguments = CommandLine.arguments
guard arguments.count == 3, let scale = Double(arguments[2]) else {
    print("usage: make-background.swift <output.png> <scale>")
    exit(1)
}
let output = URL(fileURLWithPath: arguments[1])
let width = 600.0
let height = 380.0

guard
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0),
    let context = NSGraphicsContext(bitmapImageRep: rep)
else { exit(1) }
rep.size = NSSize(width: width, height: height)

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = context
context.cgContext.scaleBy(x: scale, y: scale)

/// Converts a y measured from the top (as Finder places icons) to AppKit's y from the bottom.
@MainActor func top(_ y: Double) -> Double { height - y }

// Background: a soft, wintry gradient.
let gradient = NSGradient(
    starting: NSColor(srgbRed: 0.955, green: 0.966, blue: 0.980, alpha: 1),
    ending: NSColor(srgbRed: 0.886, green: 0.910, blue: 0.941, alpha: 1))!
gradient.draw(in: NSRect(x: 0, y: 0, width: width, height: height), angle: -90)

// A few faint flakes, placed deterministically so every build looks the same.
struct Generator {
    var seed: UInt64 = 0x5EED
    mutating func next() -> Double {
        seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double(seed >> 33) / Double(1 << 31)
    }
}
var generator = Generator()
for _ in 0..<70 {
    let x = generator.next() * width
    let y = generator.next() * height
    let r = 0.8 + generator.next() * 2.2
    let alpha = 0.18 + generator.next() * 0.35
    // Keep the instruction and the icons clear.
    if y > height - 110 && y < height - 40 && x > 90 && x < 510 { continue }
    NSColor(srgbRed: 1, green: 1, blue: 1, alpha: alpha).setFill()
    NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: r * 2, height: r * 2)).fill()
}

// A low drift along the bottom edge, echoing the app.
let drift = NSBezierPath()
drift.move(to: NSPoint(x: 0, y: 0))
drift.line(to: NSPoint(x: 0, y: 18))
var x = 0.0
while x <= width {
    let y = 18 + 7 * sin(x / 70) + 4 * sin(x / 23 + 1.3)
    drift.line(to: NSPoint(x: x, y: y))
    x += 6
}
drift.line(to: NSPoint(x: width, y: 0))
drift.close()
NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.75).setFill()
drift.fill()

// The instruction.
@MainActor func drawCentred(_ text: String, y: Double, font: NSFont, color: NSColor) {
    let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
    let size = (text as NSString).size(withAttributes: attributes)
    (text as NSString).draw(at: NSPoint(x: (width - size.width) / 2, y: top(y) - size.height), withAttributes: attributes)
}
drawCentred(
    "Drag Windowsill to Applications", y: 40, font: .systemFont(ofSize: 18, weight: .semibold),
    color: NSColor(srgbRed: 0.17, green: 0.20, blue: 0.25, alpha: 1))
drawCentred(
    "Then open it from Applications. It lives in your menu bar.", y: 68, font: .systemFont(ofSize: 12),
    color: NSColor(srgbRed: 0.40, green: 0.45, blue: 0.52, alpha: 1))

// The arrow, between the two icons (centres at x = 160 and 440, y = 200 from the top).
let arrowColor = NSColor(srgbRed: 0.52, green: 0.58, blue: 0.66, alpha: 1)
arrowColor.setStroke()
let shaft = NSBezierPath()
let start = NSPoint(x: 238, y: top(196))
let end = NSPoint(x: 362, y: top(196))
shaft.move(to: start)
shaft.curve(to: end, controlPoint1: NSPoint(x: 280, y: top(178)), controlPoint2: NSPoint(x: 320, y: top(178)))
shaft.lineWidth = 2.5
shaft.lineCapStyle = .round
shaft.stroke()
let head = NSBezierPath()
head.move(to: NSPoint(x: end.x - 11, y: end.y + 8))
head.line(to: end)
head.line(to: NSPoint(x: end.x - 12, y: end.y - 5))
head.lineWidth = 2.5
head.lineCapStyle = .round
head.lineJoinStyle = .round
head.stroke()

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else { exit(1) }
try png.write(to: output)
