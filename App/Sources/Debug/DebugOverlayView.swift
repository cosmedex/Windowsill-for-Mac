import AppKit
import WindowsillCore

/// Draws the debug overlay on each display: FPS, particle count, condition, render policy,
/// CPU estimate, desktop coverage, and an outline of the detected Dock.
@MainActor
final class DebugOverlayView: NSView {
    var stats = SceneStats() { didSet { needsDisplay = true } }
    var dock: DockPlacement = .hidden { didSet { needsDisplay = true } }
    var condition = "" { didSet { needsDisplay = true } }
    var cpuPercent: Double = 0 { didSet { needsDisplay = true } }
    var visibleFraction: Double = 1 { didSet { needsDisplay = true } }
    var layerMode: LayerMode = .desktop { didSet { needsDisplay = true } }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        drawDock()
        drawPanel()
    }

    private func drawDock() {
        guard dock.edge != .hidden else { return }
        // Dock rect is in AppKit coordinates (y up); this view is flipped.
        let rect = NSRect(
            x: dock.rect.x, y: bounds.height - dock.rect.maxY, width: dock.rect.width, height: dock.rect.height)
        let path = NSBezierPath(rect: rect.insetBy(dx: 1, dy: 1))
        path.lineWidth = 2
        path.setLineDash([6, 4], count: 2, phase: 0)
        NSColor.systemPink.withAlphaComponent(0.85).setStroke()
        path.stroke()
    }

    private func drawPanel() {
        let policyText: String =
            switch stats.policy {
            case .running(let fps):
                stats.idle
                    ? (stats.cadence == .rest ? "resting (nothing moving)" : "idle (nothing to draw)")
                    : "running, cap \(stats.cadence == .gentle ? min(fps, SceneCadence.gentleRate) : fps) fps"
            case .still: "still"
            case .paused: "paused"
            }
        let dockText =
            dock.edge == .hidden
            ? "hidden"
            : "\(dock.edge.rawValue) \(Int(dock.rect.width))×\(Int(dock.rect.height)) at (\(Int(dock.rect.x)), \(Int(dock.rect.y)))"
        let lines = [
            "Windowsill debug",
            String(format: "FPS %.0f   particles %d   CPU %.1f%%", stats.framesPerSecond, stats.particles, cpuPercent),
            "condition: \(condition)",
            "policy: \(policyText)   layer: \(layerMode.rawValue)",
            "dock: \(dockText)",
            String(format: "pile %.1f pt   desktop visible %.0f%%", stats.pileHeight, visibleFraction * 100),
        ]
        let text = lines.joined(separator: "\n")
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .regular),
            .foregroundColor: NSColor.white,
        ]
        let size = (text as NSString).boundingRect(
            with: NSSize(width: 520, height: 400), options: [.usesLineFragmentOrigin], attributes: attributes
        ).size
        let panel = NSRect(x: 16, y: 40, width: size.width + 20, height: size.height + 16)
        NSColor.black.withAlphaComponent(0.6).setFill()
        NSBezierPath(roundedRect: panel, xRadius: 8, yRadius: 8).fill()
        (text as NSString).draw(
            with: panel.insetBy(dx: 10, dy: 8), options: [.usesLineFragmentOrigin], attributes: attributes)
    }
}
