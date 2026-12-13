// Finishes the DMG window's background: takes the painted backdrop (scripts/make-dmg-backdrop.py)
// and adds the instruction and a dotted arrow in the system font, so the type matches macOS.
//
// Usage: swift make-background.swift <backdrop.png> <output.png> <scale>
// Layout must match settings.py (window 640×400, icons centred at (190, 200) and (450, 200)).

import AppKit

let arguments = CommandLine.arguments
guard arguments.count == 4, let scale = Double(arguments[3]),
    let backdrop = NSImage(contentsOfFile: arguments[1])
else {
    print("usage: make-background.swift <backdrop.png> <output.png> <scale>")
    exit(1)
}
let output = URL(fileURLWithPath: arguments[2])
let width = 640.0
let height = 400.0

guard
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0),
    let context = NSGraphicsContext(bitmapImageRep: rep)
else { exit(1) }

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = context
context.cgContext.scaleBy(x: scale, y: scale)

/// Converts a y measured from the top (as Finder places icons) to AppKit's y from the bottom.
func top(_ y: Double) -> Double { height - y }

backdrop.draw(in: NSRect(x: 0, y: 0, width: width, height: height))

func roundedFont(size: Double, weight: NSFont.Weight) -> NSFont {
    let base = NSFont.systemFont(ofSize: size, weight: weight)
    guard let descriptor = base.fontDescriptor.withDesign(.rounded) else { return base }
    return NSFont(descriptor: descriptor, size: size) ?? base
}

func drawCentred(_ text: String, y: Double, font: NSFont, color: NSColor) {
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(srgbRed: 0.05, green: 0.08, blue: 0.2, alpha: 0.35)
    shadow.shadowBlurRadius = 6
    shadow.shadowOffset = NSSize(width: 0, height: -1)
    let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .shadow: shadow]
    let size = (text as NSString).size(withAttributes: attributes)
    (text as NSString).draw(
        at: NSPoint(x: (width - size.width) / 2, y: top(y) - size.height), withAttributes: attributes)
}

drawCentred("Drag Windowsill to Applications", y: 34, font: roundedFont(size: 21, weight: .semibold), color: .white)
drawCentred(
    "Then open it from Applications. It lives in your menu bar.", y: 66,
    font: roundedFont(size: 12.5, weight: .regular), color: NSColor(white: 1, alpha: 0.78))

// A gentle dotted arc from the app to Applications, ending in a soft chevron.
let dot = NSColor(white: 1, alpha: 0.85)
dot.setFill()
let count = 13
for i in 0..<count {
    let t = Double(i) / Double(count - 1)
    let x = 262 + (378 - 262) * t
    let y = 196 - 15 * sin(.pi * t)
    let r = 1.6 + 0.6 * sin(.pi * t)
    NSBezierPath(ovalIn: NSRect(x: x - r, y: top(y) - r, width: r * 2, height: r * 2)).fill()
}
dot.setStroke()
let chevron = NSBezierPath()
chevron.move(to: NSPoint(x: 377, y: top(186)))
chevron.line(to: NSPoint(x: 386, y: top(198)))
chevron.line(to: NSPoint(x: 373, y: top(203)))
chevron.lineWidth = 2.4
chevron.lineCapStyle = .round
chevron.lineJoinStyle = .round
chevron.stroke()

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else { exit(1) }
try png.write(to: output)
