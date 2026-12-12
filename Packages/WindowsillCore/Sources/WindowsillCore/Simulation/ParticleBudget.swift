import Foundation

/// How many particles a display may ever use. Fixed in advance per intensity tier, then scaled by
/// screen area so a 13″ laptop and a 32″ display show the same density. Never grows at runtime.
public struct ParticleBudget: Equatable, Sendable {
    public var snow: Int
    public var rain: Int
    public var splashes: Int

    public init(snow: Int, rain: Int, splashes: Int) {
        self.snow = snow
        self.rain = rain
        self.splashes = splashes
    }

    public var total: Int { snow + rain + splashes }

    /// A 14″ MacBook Pro at its default scaling.
    public static let referenceArea: Double = 1512 * 982

    public static func base(for intensity: Intensity) -> ParticleBudget {
        switch intensity {
        case .subtle: ParticleBudget(snow: 350, rain: 250, splashes: 64)
        case .medium: ParticleBudget(snow: 1_000, rain: 800, splashes: 64)
        case .full: ParticleBudget(snow: 2_500, rain: 1_800, splashes: 64)
        }
    }

    public static func budget(for intensity: Intensity, screenWidth: Double, screenHeight: Double) -> ParticleBudget {
        let base = base(for: intensity)
        let scale = min(max(screenWidth * screenHeight / referenceArea, 0.6), 2)
        return ParticleBudget(
            snow: Int((Double(base.snow) * scale).rounded()),
            rain: Int((Double(base.rain) * scale).rounded()),
            splashes: base.splashes)
    }
}
