import Foundation

/// A rectangle in AppKit convention: origin at the bottom-left, y up. Foundation-only so the
/// geometry can be tested anywhere; the app converts to and from CGRect.
public struct Rect: Equatable, Codable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var minX: Double { x }
    public var minY: Double { y }
    public var maxX: Double { x + width }
    public var maxY: Double { y + height }

    public static let zero = Rect(x: 0, y: 0, width: 0, height: 0)
}

/// Which screen edge the Dock occupies on a given display.
public enum DockEdge: String, Codable, Sendable {
    case bottom
    case left
    case right
    /// Auto-hidden, or the Dock is on another display.
    case hidden
}

/// Extra knowledge about the Dock. The sandboxed build has none; the Direct build reads
/// `com.apple.dock` preferences to fill these in.
public struct DockHints: Equatable, Sendable {
    public var orientation: DockEdge?
    public var autohide: Bool?
    public var tileSize: Double?
    public var itemCount: Int?

    public init(orientation: DockEdge? = nil, autohide: Bool? = nil, tileSize: Double? = nil, itemCount: Int? = nil) {
        self.orientation = orientation
        self.autohide = autohide
        self.tileSize = tileSize
        self.itemCount = itemCount
    }

    public static let none = DockHints()
}

/// Where the Dock is on one display, in that display's local coordinates (AppKit, y up).
public struct DockPlacement: Equatable, Sendable {
    public var edge: DockEdge
    /// How far the Dock reaches into the screen from its edge, in points. 0 when hidden.
    public var thickness: Double
    /// The Dock's estimated rectangle. Its length is an estimate: the system doesn't expose it.
    public var rect: Rect

    public init(edge: DockEdge, thickness: Double, rect: Rect) {
        self.edge = edge
        self.thickness = thickness
        self.rect = rect
    }

    public static let hidden = DockPlacement(edge: .hidden, thickness: 0, rect: .zero)
}

public enum DockGeometry {
    /// A gap smaller than this between `frame` and `visibleFrame` is the auto-hide trigger strip,
    /// not a visible Dock.
    public static let minimumVisibleThickness: Double = 10
    /// Used when the real number of Dock items is unknown (sandboxed build).
    public static let estimatedItemCount = 14

    /// Works out the Dock's edge, thickness and estimated rectangle from the gap between a
    /// screen's full frame and its visible frame. Works inside the App Sandbox.
    ///
    /// - Parameters:
    ///   - screenFrame: `NSScreen.frame`, in global coordinates.
    ///   - visibleFrame: `NSScreen.visibleFrame`, in global coordinates.
    ///   - hints: Optional refinements (Direct build only).
    /// - Returns: The placement in the screen's local coordinates.
    public static func placement(screenFrame: Rect, visibleFrame: Rect, hints: DockHints = .none) -> DockPlacement {
        if hints.autohide == true {
            return .hidden
        }
        let bottomGap = visibleFrame.minY - screenFrame.minY
        let leftGap = visibleFrame.minX - screenFrame.minX
        let rightGap = screenFrame.maxX - visibleFrame.maxX

        let candidates: [(DockEdge, Double)] = [(.bottom, bottomGap), (.left, leftGap), (.right, rightGap)]
        let visible = candidates.filter { $0.1 >= minimumVisibleThickness }
        guard !visible.isEmpty else { return .hidden }

        // Prefer the orientation the preferences report; otherwise the widest gap wins.
        let chosen =
            visible.first { $0.0 == hints.orientation }
            ?? visible.max { $0.1 < $1.1 }!
        let edge = chosen.0
        let thickness = chosen.1

        let edgeLength = edge == .bottom ? screenFrame.width : screenFrame.height
        let length = estimatedLength(thickness: thickness, edgeLength: edgeLength, hints: hints)

        let rect: Rect
        switch edge {
        case .bottom:
            rect = Rect(x: (screenFrame.width - length) / 2, y: 0, width: length, height: thickness)
        case .left:
            rect = Rect(x: 0, y: (screenFrame.height - length) / 2, width: thickness, height: length)
        case .right:
            rect = Rect(
                x: screenFrame.width - thickness, y: (screenFrame.height - length) / 2, width: thickness,
                height: length)
        case .hidden:
            return .hidden
        }
        return DockPlacement(edge: edge, thickness: thickness, rect: rect)
    }

    /// The Dock's length along its edge. Without preferences we infer the icon size from the
    /// Dock's thickness and assume a typical number of items; the pile's soft taper hides error.
    static func estimatedLength(thickness: Double, edgeLength: Double, hints: DockHints) -> Double {
        let tile = hints.tileSize ?? max(16, thickness * 0.72)
        let count = Double(hints.itemCount ?? estimatedItemCount)
        let length = count * tile * 1.04 + 24
        return min(max(length, thickness * 2), edgeLength - 16)
    }
}
