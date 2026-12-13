import Foundation

/// Everything the renderer needs to know about the weather to draw, as plain numbers that can be
/// blended. Rates are 0…1 of the current intensity tier's budget.
public struct SceneConfig: Equatable, Sendable {
    /// Share of the snow budget falling, 0…1.
    public var snow: Float
    /// Share of the rain budget falling, 0…1.
    public var rain: Float
    /// 0 = fine drizzle, 1 = heavy downpour. Shapes drop size and speed.
    public var rainWeight: Float
    /// Horizontal wind, −1 (blowing left) … 1 (blowing right).
    public var wind: Float
    /// How much the wind varies, 0…1.
    public var gustiness: Float
    public var temperatureCelsius: Float
    /// 0 = night, 1 = day. Blends palettes.
    public var daylight: Float
    /// Sun glow strength, 0…1.
    public var sun: Float
    /// Where the sun is in its day: 0 = sunrise (left), 0.5 = noon (top centre), 1 = sunset (right).
    public var sunProgress: Float
    /// Sun height above the horizon, 0…1.
    public var sunHeight: Float
    /// Warm horizon tint near sunrise and sunset, 0…1.
    public var sunWarmth: Float
    /// Fog density, 0…1.
    public var fog: Float
    /// Thunderstorm strength, 0…1 (drives the rare, limited lightning).
    public var storm: Float
    /// Moon visibility on calm clear nights, 0…1.
    public var moon: Float
    /// Faint stars and a deep-blue glow along the top on clear nights, 0…1.
    public var stars: Float
    /// A faint band of cloud along the top of the screen while it rains or snows, 0…1.
    public var clouds: Float
    /// 0 = pale snow clouds, 1 = dark storm clouds.
    public var cloudDarkness: Float
    /// 0 = new … 0.5 = full … 1.
    public var moonPhase: Float
    /// Whether the settled snow may grow (snow falling and allowed).
    public var accumulates: Bool
    /// How fast the pile sinks, points per second.
    public var meltRate: Float
    /// Raindrops beading and running on the "glass", 0…1.
    public var droplets: Float
    /// Frost feathering in from the screen's corners on freezing days, 0…1.
    public var frost: Float
    /// Where the moon is between moonrise (0, left) and moonset (1, right).
    public var moonProgress: Float
    /// Moon height relative to its highest tonight, 0…1.
    public var moonHeight: Float

    public init(
        snow: Float = 0, rain: Float = 0, rainWeight: Float = 0.5, wind: Float = 0, gustiness: Float = 0.2,
        temperatureCelsius: Float = 10, daylight: Float = 1, sun: Float = 0, sunProgress: Float = 0.5,
        sunHeight: Float = 0.5, sunWarmth: Float = 0, fog: Float = 0, storm: Float = 0, moon: Float = 0,
        moonPhase: Float = 0.5, stars: Float = 0, clouds: Float = 0, cloudDarkness: Float = 0.3,
        accumulates: Bool = false, meltRate: Float = 0, droplets: Float = 0, frost: Float = 0,
        moonProgress: Float = 0.7, moonHeight: Float = 0.8
    ) {
        self.snow = snow
        self.rain = rain
        self.rainWeight = rainWeight
        self.wind = wind
        self.gustiness = gustiness
        self.temperatureCelsius = temperatureCelsius
        self.daylight = daylight
        self.sun = sun
        self.sunProgress = sunProgress
        self.sunHeight = sunHeight
        self.sunWarmth = sunWarmth
        self.fog = fog
        self.storm = storm
        self.moon = moon
        self.moonPhase = moonPhase
        self.stars = stars
        self.clouds = clouds
        self.cloudDarkness = cloudDarkness
        self.accumulates = accumulates
        self.meltRate = meltRate
        self.droplets = droplets
        self.frost = frost
        self.moonProgress = moonProgress
        self.moonHeight = moonHeight
    }

    /// Nothing happening: what the scene fades toward when data goes stale.
    public static let calm = SceneConfig()

    /// Blends two configs. `t` is clamped to 0…1. Discrete values switch at the midpoint, except
    /// the moon phase, which takes the target's (it only changes over days).
    public static func interpolate(_ a: SceneConfig, _ b: SceneConfig, _ t: Float) -> SceneConfig {
        let t = min(max(t, 0), 1)
        func mix(_ x: Float, _ y: Float) -> Float { x + (y - x) * t }
        return SceneConfig(
            snow: mix(a.snow, b.snow), rain: mix(a.rain, b.rain), rainWeight: mix(a.rainWeight, b.rainWeight),
            wind: mix(a.wind, b.wind), gustiness: mix(a.gustiness, b.gustiness),
            temperatureCelsius: mix(a.temperatureCelsius, b.temperatureCelsius), daylight: mix(a.daylight, b.daylight),
            sun: mix(a.sun, b.sun), sunProgress: mix(a.sunProgress, b.sunProgress),
            sunHeight: mix(a.sunHeight, b.sunHeight), sunWarmth: mix(a.sunWarmth, b.sunWarmth), fog: mix(a.fog, b.fog),
            storm: mix(a.storm, b.storm), moon: mix(a.moon, b.moon), moonPhase: b.moonPhase,
            stars: mix(a.stars, b.stars), clouds: mix(a.clouds, b.clouds),
            cloudDarkness: mix(a.cloudDarkness, b.cloudDarkness),
            accumulates: t < 0.5 ? a.accumulates : b.accumulates, meltRate: mix(a.meltRate, b.meltRate),
            droplets: mix(a.droplets, b.droplets), frost: mix(a.frost, b.frost),
            moonProgress: mix(a.moonProgress, b.moonProgress), moonHeight: mix(a.moonHeight, b.moonHeight))
    }
}

/// Which effects the user has switched on.
public struct EffectToggles: Equatable, Sendable {
    public var snow: Bool
    public var rain: Bool
    public var accumulation: Bool
    public var sun: Bool
    public var fog: Bool
    public var lightning: Bool
    public var raindrops: Bool
    public var frost: Bool

    public init(
        snow: Bool = true, rain: Bool = true, accumulation: Bool = true, sun: Bool = true, fog: Bool = true,
        lightning: Bool = true, raindrops: Bool = true, frost: Bool = true
    ) {
        self.snow = snow
        self.rain = rain
        self.accumulation = accumulation
        self.sun = sun
        self.fog = fog
        self.lightning = lightning
        self.raindrops = raindrops
        self.frost = frost
    }

    public static let all = EffectToggles()
}

/// An eased blend from one config to another over a fixed time.
public struct SceneTransition: Equatable, Sendable {
    public var from: SceneConfig
    public var to: SceneConfig
    public var start: Date
    public var duration: TimeInterval

    public init(from: SceneConfig, to: SceneConfig, start: Date, duration: TimeInterval) {
        self.from = from
        self.to = to
        self.start = start
        self.duration = duration
    }

    public func progress(at date: Date) -> Float {
        guard duration > 0 else { return 1 }
        let t = Float(min(max(date.timeIntervalSince(start) / duration, 0), 1))
        return t * t * (3 - 2 * t)
    }

    public func value(at date: Date) -> SceneConfig {
        SceneConfig.interpolate(from, to, progress(at: date))
    }

    public func isFinished(at date: Date) -> Bool {
        date.timeIntervalSince(start) >= duration
    }
}
