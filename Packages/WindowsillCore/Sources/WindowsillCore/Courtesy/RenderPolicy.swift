import Foundation

public enum ThermalLevel: Int, Comparable, Sendable {
    case nominal
    case fair
    case serious
    case critical

    public static func < (lhs: ThermalLevel, rhs: ThermalLevel) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// What the Mac is doing right now, as far as drawing weather is concerned.
public struct EnvironmentState: Equatable, Sendable {
    public var userPaused = false
    public var screenLocked = false
    public var displayAsleep = false
    /// The window reports itself fully covered.
    public var occluded = false
    /// Share of this display's desktop not covered by app windows (Desktop mode), 0…1.
    public var visibleFraction: Double = 1
    public var frontmostAppIsFullScreen = false
    public var onBattery = false
    public var lowPowerMode = false
    public var thermal: ThermalLevel = .nominal
    public var reduceMotion = false

    public init() {}
}

/// How a display's scene should run.
public enum RenderPolicy: Equatable, Sendable {
    /// Animate at up to this many frames per second.
    case running(fps: Int)
    /// Draw one still, gently shaded frame and stop.
    case still
    /// Draw nothing.
    case paused

    public static let normalFrameRate = 60
    /// Below this share of uncovered desktop, nobody can see the weather: stop drawing.
    public static let minimumVisibleFraction = 0.03

    public static func decide(
        _ state: EnvironmentState, batteryFrameRate: Int, lowPowerBehavior: LowPowerBehavior
    ) -> RenderPolicy {
        if state.userPaused || state.screenLocked || state.displayAsleep {
            return .paused
        }
        if state.occluded || state.frontmostAppIsFullScreen || state.visibleFraction < minimumVisibleFraction {
            return .paused
        }
        if state.lowPowerMode || state.thermal >= .serious {
            return lowPowerBehavior == .pause ? .paused : .still
        }
        if state.reduceMotion {
            return .still
        }
        var fps = normalFrameRate
        if state.onBattery { fps = min(fps, batteryFrameRate) }
        if state.thermal == .fair { fps = min(fps, 30) }
        return .running(fps: fps)
    }
}

/// Lightning with a strict photosensitivity limit: at most one flash per 20 seconds, a brightness
/// rise under 8 %, ramps of at least 150 ms, and never with Reduce Motion.
public struct LightningScheduler: Sendable {
    public static let minimumGap: Double = 20
    public static let rampUp: Double = 0.15
    public static let decay: Double = 0.5
    /// Peak added brightness (as overlay alpha). Kept under 8 %.
    public static let peakBrightness: Float = 0.07

    private var rng: SplitMix64
    private var nextFlashAt: Double
    private var flashStartedAt: Double = -.infinity
    public private(set) var flashStarts: [Double] = []

    public init(seed: UInt64 = 7, now: Double = 0) {
        rng = SplitMix64(seed: seed)
        nextFlashAt = now + Self.minimumGap
    }

    /// Advances to `time` (seconds) and returns the flash brightness to draw now (0…peak).
    public mutating func brightness(at time: Double, storm: Float, enabled: Bool, reduceMotion: Bool) -> Float {
        let sinceStart = time - flashStartedAt
        var level: Float = 0
        if sinceStart >= 0 && sinceStart < Self.rampUp {
            level = Float(sinceStart / Self.rampUp)
        } else if sinceStart >= Self.rampUp && sinceStart < Self.rampUp + Self.decay {
            level = Float(1 - (sinceStart - Self.rampUp) / Self.decay)
        }

        guard enabled, !reduceMotion, storm > 0.3 else {
            return level * Self.peakBrightness
        }
        if time >= nextFlashAt && time - flashStartedAt >= Self.minimumGap {
            flashStartedAt = time
            flashStarts.append(time)
            if flashStarts.count > 16 { flashStarts.removeFirst() }
            // Rare: every 25–90 s in a full storm, less often in a weaker one.
            let spread = Double(rng.nextFloat()) * 65 + 25
            nextFlashAt = time + max(Self.minimumGap, spread / Double(max(storm, 0.3)))
        }
        return level * Self.peakBrightness
    }
}

/// A tiny, fast, deterministic random generator so simulations are reproducible in tests.
public struct SplitMix64: Sendable {
    private var state: UInt64

    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Uniform in 0..<1.
    public mutating func nextFloat() -> Float {
        Float(next() >> 40) / Float(1 << 24)
    }

    public mutating func nextFloat(in range: ClosedRange<Float>) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * nextFloat()
    }
}
