// Shows an image as the desktop wallpaper, in a window just above the system wallpaper and below
// Windowsill (which sits at desktop level + 1). Used on CI, where changing the real wallpaper would
// need permissions nobody can grant.
//
// Usage: swift show-wallpaper.swift <image.png>

import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
guard CommandLine.arguments.count == 2, let image = NSImage(contentsOfFile: CommandLine.arguments[1]) else {
    print("usage: show-wallpaper.swift <image.png>")
    exit(1)
}

var windows: [NSWindow] = []
for screen in NSScreen.screens {
    let window = NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
    window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
    window.ignoresMouseEvents = true
    let view = NSImageView(frame: NSRect(origin: .zero, size: screen.frame.size))
    view.image = image
    view.imageScaling = .scaleAxesIndependently
    window.contentView = view
    window.setFrame(screen.frame, display: true)
    window.orderFront(nil)
    windows.append(window)
}
app.run()
