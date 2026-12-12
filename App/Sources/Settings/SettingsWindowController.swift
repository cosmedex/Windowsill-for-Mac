import AppKit
import SwiftUI

/// Owns the Settings window. We build it ourselves instead of using SwiftUI's `Settings` scene,
/// which is unreliable in menu bar (LSUIElement) apps: it opens behind the frontmost app, and
/// finding its window means matching a private identifier.
@MainActor
final class SettingsWindowController {
    private let model: AppModel
    private var window: NSWindow?

    init(model: AppModel) {
        self.model = model
    }

    func show() {
        let window = window ?? makeWindow()
        self.window = window
        if !window.isVisible {
            window.center()
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let tabs = NSTabViewController()
        tabs.tabStyle = .toolbar
        tabs.transitionOptions = [.allowUserInteraction]

        for pane in SettingsPane.allCases {
            let hosting = NSHostingController(rootView: pane.view(model: model))
            // The window takes each pane's own height when its tab is chosen.
            hosting.sizingOptions = [.preferredContentSize]
            hosting.title = pane.title
            let item = NSTabViewItem(viewController: hosting)
            item.label = pane.title
            item.image = NSImage(systemSymbolName: pane.symbolName, accessibilityDescription: pane.title)
            tabs.addTabViewItem(item)
        }

        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName("WindowsillSettings")
        return window
    }
}
