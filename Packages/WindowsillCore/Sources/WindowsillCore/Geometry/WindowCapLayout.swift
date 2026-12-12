import Foundation

/// An app window's frame on one display, in points from that display's top-left (y down).
public struct WindowFrame: Equatable, Sendable {
    public var id: Int
    public var minX: Double
    public var minY: Double
    public var maxX: Double
    public var maxY: Double

    public init(id: Int, minX: Double, minY: Double, maxX: Double, maxY: Double) {
        self.id = id
        self.minX = minX
        self.minY = minY
        self.maxX = maxX
        self.maxY = maxY
    }
}

/// Works out where snow can settle on window tops (Overlay mode): the parts of each window's top
/// edge that no window in front of it covers.
public enum WindowCapLayout {
    public static let minimumWidth: Double = 80
    public static let maximumCaps = 12
    /// Tops closer than this to the screen's top sit under the menu bar.
    public static let topInset: Double = 30

    /// - Parameter windows: Windows in front-to-back order, as `CGWindowListCopyWindowInfo` returns them.
    public static func caps(windows: [WindowFrame], screenWidth: Double, screenHeight: Double) -> [WindowCap] {
        var caps: [WindowCap] = []
        for (index, window) in windows.enumerated() {
            let top = window.minY
            guard top > topInset, top < screenHeight - 40 else { continue }
            var segments = [(max(window.minX, 0), min(window.maxX, screenWidth))]
            for front in windows[..<index] where front.minY <= top && front.maxY >= top {
                segments = subtract(segments, front.minX, front.maxX)
            }
            for (segmentIndex, segment) in segments.enumerated() where segment.1 - segment.0 >= minimumWidth {
                caps.append(
                    WindowCap(
                        id: window.id &* 16 &+ segmentIndex, minX: Float(segment.0), maxX: Float(segment.1),
                        top: Float(top)))
                if caps.count == maximumCaps { return caps }
            }
        }
        return caps
    }

    static func subtract(_ segments: [(Double, Double)], _ low: Double, _ high: Double) -> [(Double, Double)] {
        var result: [(Double, Double)] = []
        for (a, b) in segments {
            if high <= a || low >= b {
                result.append((a, b))
                continue
            }
            if low > a { result.append((a, low)) }
            if high < b { result.append((high, b)) }
        }
        return result
    }
}
