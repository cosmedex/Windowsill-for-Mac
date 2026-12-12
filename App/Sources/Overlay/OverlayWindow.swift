import AppKit
import WindowsillCore

/// A borderless, transparent, click-through window covering one display.
@MainActor
final class OverlayWindow: NSWindow {
    let sceneView: SceneView
    let debugView: DebugOverlayView

    init(screen: NSScreen, sceneView: SceneView) {
        self.sceneView = sceneView
        debugView = DebugOverlayView(frame: NSRect(origin: .zero, size: screen.frame.size))
        super.init(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]

        let container = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        container.wantsLayer = true
        container.autoresizesSubviews = true
        sceneView.frame = container.bounds
        sceneView.autoresizingMask = [.width, .height]
        debugView.frame = container.bounds
        debugView.autoresizingMask = [.width, .height]
        container.addSubview(sceneView)
        container.addSubview(debugView)
        contentView = container
        setFrame(screen.frame, display: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Desktop mode: just above the wallpaper, behind desktop icons and every app window.
    /// Overlay mode: above app windows, just below the Dock, which stays in front of the snow.
    func apply(layerMode: LayerMode) {
        switch layerMode {
        case .desktop:
            level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        case .overlay:
            level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) - 1)
        }
    }
}
