import AppKit
import SwiftUI

/// The first-launch panel: a frosted pane the desktop's weather shows through. When it's done it
/// dissolves, and (when it's snowing) its flakes spill out onto the desktop.
@MainActor
final class WelcomeWindowController: NSObject, NSWindowDelegate {
    private let model: AppModel
    private var window: NSWindow?
    private var isDismissing = false

    init(model: AppModel) {
        self.model = model
        super.init()
    }

    /// Closing the panel any way (Done, Not Now, the close button) counts as finishing it.
    func windowWillClose(_ notification: Notification) {
        model.welcomeDidClose()
    }

    func show() {
        let window = window ?? makeWindow()
        self.window = window
        window.alphaValue = 1
        window.center()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.close()
    }

    /// Melts the panel away. With Reduce Motion it simply fades.
    func dismiss(spillingSnow: Bool) {
        guard let window, window.isVisible, !isDismissing else {
            model.welcomeDidClose()
            return
        }
        isDismissing = true
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let frame = window.frame
        if spillingSnow && !reduceMotion {
            model.overlay?.spillSnow(from: frame.insetBy(dx: 24, dy: 24))
        }
        let duration = reduceMotion ? 0.2 : 0.75
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            window.animator().alphaValue = 0
            if !reduceMotion {
                window.animator().setFrame(frame.offsetBy(dx: 0, dy: -16), display: true)
            }
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(duration + 0.05))
            guard let self, let window = self.window else { return }
            window.orderOut(nil)
            window.setFrame(frame, display: false)
            window.alphaValue = 1
            self.isDismissing = false
            self.model.welcomeDidClose()
        }
    }

    private func makeWindow() -> NSWindow {
        let hosting = NSHostingController(rootView: WelcomeView(model: model))
        hosting.sizingOptions = [.preferredContentSize]
        let window = NSWindow(contentViewController: hosting)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = "Welcome to Windowsill"
        // Transparent, so the frosted material shows the desktop (and its weather) through it.
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isReleasedWhenClosed = false
        window.isMovableByWindowBackground = true
        window.delegate = self
        return window
    }
}

/// After the welcome: a small bubble under the menu bar icon, "Windowsill lives up here", that
/// fades away by itself. Solves "where did the app go?" for a menu bar app without a Dock icon.
@MainActor
final class MenuBarPointer {
    private var panel: NSPanel?

    func show() {
        guard panel == nil, let anchor = Self.statusItemFrame() ?? Self.fallbackAnchor() else { return }
        let size = CGSize(width: 250, height: 74)
        let visible = (NSScreen.screens.first { $0.frame.intersects(anchor) } ?? NSScreen.main)?.visibleFrame ?? .zero
        var origin = CGPoint(x: anchor.midX - size.width / 2, y: anchor.minY - size.height - 4)
        origin.x = min(max(origin.x, visible.minX + 8), visible.maxX - size.width - 8)

        let panel = NSPanel(
            contentRect: CGRect(origin: origin, size: size), styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        panel.contentView = NSHostingView(rootView: PointerBubble(arrowX: anchor.midX - origin.x))
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        self.panel = panel

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.35
            panel.animator().alphaValue = 1
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard let panel = self?.panel else { return }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.6
                panel.animator().alphaValue = 0
            }
            try? await Task.sleep(for: .seconds(0.7))
            panel.orderOut(nil)
            self?.panel = nil
        }
    }

    /// The menu bar extra's own window: its frame is the icon's frame on screen.
    private static func statusItemFrame() -> CGRect? {
        NSApp.windows.first { $0.className.contains("StatusBarWindow") && $0.isVisible && $0.frame.width < 400 }?
            .frame
    }

    /// If macOS hides how to find the icon, point at the right side of the menu bar instead.
    private static func fallbackAnchor() -> CGRect? {
        guard let screen = NSScreen.main else { return nil }
        let menuBarHeight = screen.frame.maxY - screen.visibleFrame.maxY
        return CGRect(x: screen.frame.maxX - 220, y: screen.frame.maxY - menuBarHeight, width: 24, height: menuBarHeight)
    }
}

private struct PointerBubble: View {
    let arrowX: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            Triangle()
                .fill(.regularMaterial)
                .frame(width: 18, height: 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .offset(x: arrowX - 9)
            VStack(alignment: .leading, spacing: 3) {
                Text("Windowsill lives up here").font(.headline)
                Text("Weather, intensity and pause are in this menu.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private struct Triangle: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
            return path
        }
    }
}
