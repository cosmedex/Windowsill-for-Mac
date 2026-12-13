import Foundation

/// A 1D heightfield of settled snow along the bottom of one display.
///
/// Coordinates are in points along the screen's width. Each column has:
/// - `baseline`: where the snow sits (the top of the Dock inside its span, the screen edge elsewhere),
/// - `capacity`: the tallest it may grow there (tallest behind the Dock, tapering away from it),
/// - `shelter`: how much of the snow landing there stays (drifts collect where the Dock shelters them).
public struct Heightfield: Codable, Equatable, Sendable {
    public let columnWidth: Float
    public private(set) var width: Float
    public private(set) var heights: [Float]
    public private(set) var baseline: [Float]
    public private(set) var capacity: [Float]
    public private(set) var shelter: [Float]

    /// How one landing spreads over neighbouring columns (allocated once, not per flake).
    static let depositWeights: [Float] = [0.1, 0.2, 0.4, 0.2, 0.1]

    /// The steepest slope the pile holds, in points of height per point of width.
    public static let reposeSlope: Float = 0.35

    public init(width: Float, columnWidth: Float = 4) {
        self.columnWidth = columnWidth
        self.width = max(width, columnWidth)
        let count = Int((self.width / columnWidth).rounded(.up)) + 1
        heights = Array(repeating: 0, count: count)
        baseline = Array(repeating: 0, count: count)
        capacity = Array(repeating: 0, count: count)
        shelter = Array(repeating: 0, count: count)
    }

    public var count: Int { heights.count }

    public func x(ofColumn index: Int) -> Float { Float(index) * columnWidth }

    public var maxHeight: Float { heights.max() ?? 0 }
    public var volume: Float { heights.reduce(0, +) * columnWidth }

    /// Shapes the pile for a Dock placement. Existing snow is kept where it still fits.
    ///
    /// - Parameters:
    ///   - dock: The Dock on this display (local coordinates).
    ///   - screenWidth: The display's width in points.
    ///   - maxVisibleHeight: The tallest the pile may get behind the Dock, in points.
    public mutating func configure(dock: DockPlacement, screenWidth: Float, maxVisibleHeight: Float) {
        if abs(screenWidth - width) > 0.5 {
            self = Heightfield(width: screenWidth, columnWidth: columnWidth)
        }
        let w = width
        for i in 0..<count {
            let x = self.x(ofColumn: i)
            let profile = Self.profile(x: x, width: w, dock: dock)
            baseline[i] = profile.baseline
            capacity[i] = maxVisibleHeight * profile.capacity + profile.bank
            shelter[i] = profile.shelter * Self.catchment(x: x)
            heights[i] = min(heights[i], capacity[i])
        }
    }

    /// baseline: where snow sits (points); capacity: 0…1 of the drift's height; shelter: 0…1;
    /// bank: extra room, in points, where snow can bank up against the side of the Dock.
    typealias Profile = (baseline: Float, capacity: Float, shelter: Float, bank: Float)

    /// How readily snow collects at `x`, 0.7…1.3. Real drifts aren't even: little eddies catch more
    /// in some places than others, so over minutes the pile grows hummocks instead of a flat band.
    /// Fixed per screen position, so the shape stays put rather than shimmering.
    static func catchment(x: Float) -> Float {
        1 + 0.14 * sin(x / 47 + 0.7) + 0.09 * sin(x / 19.3 + 2.1) + 0.05 * sin(x / 8.3 + 4.4)
    }

    /// The pile's shape around the Dock: (baseline, capacity 0…1, shelter 0…1) at `x`.
    static func profile(x: Float, width: Float, dock: DockPlacement) -> Profile {
        switch dock.edge {
        case .bottom:
            let start = Float(dock.rect.minX)
            let end = Float(dock.rect.maxX)
            let thickness = Float(dock.thickness)
            // The Dock's length is estimated, so the bank starts a little inside the estimate and
            // tucks under the Dock's end: no gap between snow and Dock, and the Dock hides the seam.
            let tuck = min(thickness * 0.25, 18)
            let inside = min(x - start, end - x)
            let outside = inside >= tuck ? 0 : max(start - x, x - end, 0) + 0.001
            // On top of the Dock the snow sits on its top edge. Beside it, snow lies on the ground
            // (the screen's bottom edge) and banks up against the Dock's ends, as a real drift does
            // against a wall, tapering away over about two Dock thicknesses.
            let baseline: Float = outside > 0 ? 0 : thickness
            let bank: Float = outside > 0 ? thickness * 0.9 * (1 - smoothstep(0, thickness * 2.2, outside)) : 0
            let falloff = max(width * 0.22, 1)
            let capacity = 0.35 + 0.65 * (1 - smoothstep(0, falloff, outside))
            let shelter = 0.3 + 0.7 * (1 - smoothstep(0, falloff, outside)) + 0.4 * bank / max(thickness, 1)
            return (baseline, capacity, shelter, bank)
        case .left, .right:
            // Snow can't settle on a vertical edge, so it banks into the bottom corner on the Dock's side.
            let fromDockSide = dock.edge == .left ? x : width - x
            let reach = max(width * 0.35, 1)
            let t = 1 - smoothstep(0, reach, fromDockSide)
            return (0, 0.3 + 0.7 * t, 0.3 + 0.7 * t, 0)
        case .hidden:
            // No Dock to shelter behind: a low, even drift along the bottom, slightly fuller mid-screen.
            let centre = 1 - abs(x / max(width, 1) * 2 - 1)
            return (0, 0.45 + 0.2 * centre, 0.45 + 0.2 * centre, 0)
        }
    }

    /// The height of the snow surface (baseline + pile) at `x`, linearly interpolated.
    public func surface(atX x: Float) -> Float {
        let position = min(max(x / columnWidth, 0), Float(count - 1))
        let i = Int(position)
        let j = min(i + 1, count - 1)
        let t = position - Float(i)
        let a = baseline[i] + heights[i]
        let b = baseline[j] + heights[j]
        return a + (b - a) * t
    }

    /// Adds snow landing at `x`. `amount` is in points of height before sheltering; it spreads
    /// over a few columns so the pile grows soft rather than spiky.
    public mutating func deposit(atX x: Float, amount: Float) {
        guard amount > 0, x >= 0, x <= width else { return }
        let centre = Int((x / columnWidth).rounded())
        for (offset, weight) in zip(-2...2, Self.depositWeights) {
            let i = centre + offset
            guard i >= 0, i < count else { continue }
            heights[i] = min(heights[i] + amount * weight * shelter[i], capacity[i])
        }
    }

    /// Lets steep spots slump toward the angle of repose, comparing the snow's actual surface
    /// (so snow on top of the Dock can slide off its ends onto the bank below). Leaves small bumps
    /// alone, which keeps the silhouette gently uneven rather than flat.
    public mutating func relax(iterations: Int = 1) {
        let maxStep = Self.reposeSlope * columnWidth
        for _ in 0..<iterations {
            for i in 0..<(count - 1) {
                let difference = (baseline[i] + heights[i]) - (baseline[i + 1] + heights[i + 1])
                guard abs(difference) > maxStep else { continue }
                let wanted = (abs(difference) - maxStep) * 0.25
                if difference > 0 {
                    let transfer = min(wanted, heights[i])
                    heights[i] -= transfer
                    heights[i + 1] = min(heights[i + 1] + transfer, capacity[i + 1])
                } else {
                    let transfer = min(wanted, heights[i + 1])
                    heights[i + 1] -= transfer
                    heights[i] = min(heights[i] + transfer, capacity[i])
                }
            }
        }
    }

    /// Sinks the pile by `pointsPerSecond × dt`, a little faster where it's thin so edges recede first.
    public mutating func melt(dt: Float, pointsPerSecond: Float) {
        guard pointsPerSecond > 0, dt > 0 else { return }
        for i in 0..<count where heights[i] > 0 {
            let thinBoost: Float = heights[i] < 3 ? 1.5 : 1
            heights[i] = max(0, heights[i] - pointsPerSecond * thinBoost * dt)
        }
    }

    /// Fills the pile to `fraction` of its capacity with a gently uneven crest, then lets it settle.
    /// For demos and screenshots, where waiting 15 minutes for a drift isn't practical.
    public mutating func fill(fraction: Float, seed: UInt64 = 5) {
        var rng = SplitMix64(seed: seed)
        let phaseA = rng.nextFloat() * 6.283
        let phaseB = rng.nextFloat() * 6.283
        for i in 0..<count {
            // Rolling hummocks with smaller lumps on top: a drift, not a tube and not grass.
            let x = Float(i) * columnWidth
            let undulation =
                0.12 * sin(x / 83 + phaseA) + 0.08 * sin(x / 31 + phaseB) + 0.04 * sin(x / 12.7 + phaseA * 2)
            heights[i] = min(capacity[i], capacity[i] * fraction * (0.88 + undulation))
        }
        relax(iterations: 60)
    }

    public mutating func clear() {
        for i in 0..<count { heights[i] = 0 }
    }

    /// Restores heights saved earlier (e.g. across a relaunch), clamped to the current capacity.
    public mutating func restore(heights saved: [Float]) {
        guard saved.count == count else { return }
        for i in 0..<count {
            heights[i] = min(max(saved[i], 0), capacity[i])
        }
    }
}

func smoothstep(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
    guard edge1 != edge0 else { return x < edge0 ? 0 : 1 }
    let t = min(max((x - edge0) / (edge1 - edge0), 0), 1)
    return t * t * (3 - 2 * t)
}
