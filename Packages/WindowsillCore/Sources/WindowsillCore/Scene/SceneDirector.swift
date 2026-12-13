import Foundation

/// Turns weather into a `SceneConfig`, and blends smoothly from one scene to the next.
public struct SceneDirector: Sendable {
    /// Live weather changes take this long to blend in.
    public static let liveTransition: TimeInterval = 45
    /// A weather picked from the menu blends in quickly, so it feels responsive.
    public static let forcedTransition: TimeInterval = 4
    /// Data older than this starts fading toward calm…
    public static let staleAfter: TimeInterval = 2 * 60 * 60
    /// …and is fully calm this much later.
    public static let staleFade: TimeInterval = 30 * 60
    /// Used for the sun and moon when no location is known yet.
    public static let fallbackLatitude = 45.0

    public private(set) var transition: SceneTransition

    public init(initial: SceneConfig = .calm, now: Date = Date()) {
        transition = SceneTransition(from: initial, to: initial, start: now, duration: 0)
    }

    public func current(at date: Date) -> SceneConfig {
        transition.value(at: date)
    }

    public var target: SceneConfig { transition.to }

    /// Starts blending toward `target` from wherever the scene is now. Ignores no-op updates so a
    /// refresh with the same weather doesn't restart a transition.
    /// - Returns: Whether the target changed (a no-op refresh returns false).
    @discardableResult
    public mutating func setTarget(_ target: SceneConfig, at date: Date, duration: TimeInterval) -> Bool {
        guard !Self.isClose(target, transition.to) else { return false }
        transition = SceneTransition(from: current(at: date), to: target, start: date, duration: duration)
        return true
    }

    static func isClose(_ a: SceneConfig, _ b: SceneConfig) -> Bool {
        let values: [(Float, Float)] = [
            (a.snow, b.snow), (a.rain, b.rain), (a.rainWeight, b.rainWeight), (a.wind, b.wind),
            (a.gustiness, b.gustiness), (a.sun, b.sun), (a.sunHeight, b.sunHeight), (a.sunWarmth, b.sunWarmth),
            (a.fog, b.fog), (a.storm, b.storm), (a.moon, b.moon), (a.daylight, b.daylight),
            (a.sunProgress, b.sunProgress), (a.stars, b.stars), (a.clouds, b.clouds),
            (a.cloudDarkness, b.cloudDarkness), (a.moonPhase, b.moonPhase), (a.droplets, b.droplets),
            (a.frost, b.frost), (a.moonProgress, b.moonProgress), (a.moonHeight, b.moonHeight),
        ]
        return a.accumulates == b.accumulates && abs(a.meltRate - b.meltRate) < 0.0005
            && abs(a.temperatureCelsius - b.temperatureCelsius) < 0.5 && values.allSatisfy { abs($0.0 - $0.1) < 0.01 }
    }

    // MARK: - Weather → scene

    /// 1 while data is fresh, falling to 0 as it goes stale.
    public static func freshness(age: TimeInterval) -> Float {
        guard age > staleAfter else { return 1 }
        return Float(max(0, 1 - (age - staleAfter) / staleFade))
    }

    /// The scene for live weather.
    public static func config(
        for snapshot: WeatherSnapshot, effects: EffectToggles, date: Date
    ) -> SceneConfig {
        let freshness = freshness(age: date.timeIntervalSince(snapshot.fetchedAt))
        let hours = 0.25
        var config = SceneConfig()
        config.temperatureCelsius = Float(snapshot.temperatureCelsius)

        // Precipitation: the condition sets a floor so "snow" always looks like snow; the measured
        // amount pushes toward the top of the range, saturating so outliers don't explode.
        let snowPerHour = snapshot.snowfallCentimetres / hours
        let rainPerHour = snapshot.rainMillimetres / hours
        let snowAmount = Float(1 - exp(-snowPerHour / 1.5))
        let rainAmount = Float(1 - exp(-rainPerHour / 5))
        switch snapshot.condition {
        case .snow:
            config.snow = max(0.4, 0.4 + 0.45 * snowAmount)
        case .heavySnow:
            config.snow = max(0.8, 0.75 + 0.25 * snowAmount)
        case .drizzle:
            config.rain = 0.18
            config.rainWeight = 0.1
        case .rain:
            config.rain = 0.4 + 0.35 * rainAmount
            config.rainWeight = 0.45 + 0.3 * rainAmount
        case .heavyRain:
            config.rain = 0.8 + 0.2 * rainAmount
            config.rainWeight = 0.9
        case .freezingRain:
            config.rain = 0.35
            config.rainWeight = 0.35
            config.snow = 0.12
        case .thunderstorm:
            config.rain = 0.85
            config.rainWeight = 1
            config.storm = 1
        case .fog:
            config.fog = Float(min(1, max(0.35, 1 - snapshot.visibilityMetres / 2_000)))
        case .clear, .partlyCloudy, .overcast:
            break
        }
        // Mixed precipitation reported by amount even when the code disagrees.
        if snapshot.snowfallCentimetres > 0.01 && config.snow == 0 && snapshot.temperatureCelsius < 2 {
            config.snow = 0.25 + 0.5 * snowAmount
        }

        let windSpeed = min(snapshot.windSpeedKilometresPerHour / 45, 1)
        // Screens have no compass: wind from the west (270°) blows to the right, as on a map.
        let eastward = -sin(snapshot.windDirectionDegrees * .pi / 180)
        config.wind = Float(eastward * windSpeed)
        config.gustiness = Float(0.15 + 0.5 * windSpeed)

        applySky(
            to: &config, date: date, latitude: snapshot.coordinate.latitude,
            longitude: snapshot.coordinate.longitude, isDay: snapshot.isDay, cloudCover: snapshot.cloudCover,
            clearSky: snapshot.condition == .clear || snapshot.condition == .partlyCloudy, sunrise: snapshot.sunrise,
            sunset: snapshot.sunset)
        applyClouds(to: &config, cloudCover: snapshot.cloudCover)
        applyGlass(to: &config)
        applyAccumulation(to: &config)
        config = apply(effects: effects, to: config)

        // Stale data fades toward calm; the pile stays and slowly settles.
        if freshness < 1 {
            config.snow *= freshness
            config.rain *= freshness
            config.storm *= freshness
            config.fog *= freshness
            config.clouds *= freshness
            config.wind *= freshness
            config.droplets *= freshness
            config.accumulates = config.accumulates && freshness > 0.5
        }
        return config
    }

    /// The scene for a weather picked from the menu.
    public static func config(
        for forced: ForcedWeather, effects: EffectToggles, date: Date, coordinate: RoundedCoordinate?
    ) -> SceneConfig {
        var config = SceneConfig()
        var clearSky = false
        switch forced {
        case .snow:
            config.snow = 0.5
            config.wind = 0.08
            config.temperatureCelsius = -2
        case .heavySnow:
            config.snow = 0.92
            config.wind = 0.3
            config.gustiness = 0.5
            config.temperatureCelsius = -6
        case .rain:
            config.rain = 0.55
            config.rainWeight = 0.55
            config.wind = 0.12
            config.temperatureCelsius = 9
        case .drizzle:
            config.rain = 0.2
            config.rainWeight = 0.1
            config.temperatureCelsius = 11
        case .storm:
            config.rain = 0.9
            config.rainWeight = 1
            config.storm = 1
            config.wind = 0.4
            config.gustiness = 0.6
            config.temperatureCelsius = 19
        case .sun:
            clearSky = true
            config.temperatureCelsius = 24
        case .fog:
            config.fog = 0.75
            config.temperatureCelsius = 6
        case .clear:
            clearSky = true
            config.temperatureCelsius = 12
        }
        let latitude = coordinate?.latitude ?? fallbackLatitude
        let longitude = coordinate?.longitude ?? 0
        applySky(
            to: &config, date: date, latitude: latitude, longitude: longitude, isDay: forced.isDay,
            cloudCover: clearSky ? 0 : 90, clearSky: clearSky, forceSunVisible: forced == .sun)
        if forced == .clear {
            // "Clear night" previews the night look whatever the hour.
            config.daylight = 0
            config.sun = 0
            config.moon = 1
            config.stars = 1
        }
        applyClouds(to: &config, cloudCover: clearSky ? 0 : 90)
        applyGlass(to: &config)
        applyAccumulation(to: &config)
        return apply(effects: effects, to: config)
    }

    // MARK: - Pieces

    static func applySky(
        to config: inout SceneConfig, date: Date, latitude: Double, longitude: Double, isDay: Bool, cloudCover: Double,
        clearSky: Bool, forceSunVisible: Bool = false, sunrise: Date? = nil, sunset: Date? = nil
    ) {
        let sun = SolarPosition.position(at: date, latitude: latitude, longitude: longitude)
        // Daylight eases across civil twilight (−6° … +6°).
        let daylight = Float(min(max((sun.elevation + 6) / 12, 0), 1))
        config.daylight = isDay ? max(daylight, 0.35) : min(daylight, 0.25)

        // The glow follows the real sun from sunrise (left) over the top at solar noon to sunset
        // (right). Its height is relative to today's noon elevation, so it always peaks at the top.
        var span = SolarPosition.daylightSpan(containing: date, latitude: latitude, longitude: longitude)
        if let sunrise, let sunset, sunset > sunrise, abs(sunrise.timeIntervalSince(date)) < 86_400 {
            span = SolarPosition.DaylightSpan(
                sunrise: sunrise, sunset: sunset, noonElevation: span?.noonElevation ?? 45)
        }
        var progress = span?.progress(at: date)
        var height = span.map { max(sun.elevation, 0) / max($0.noonElevation, 1) } ?? 0
        if forceSunVisible && progress == nil {
            // "Sun" chosen at night: preview a late-morning sun.
            progress = 0.4
            height = 0.85
        }
        config.sunProgress = Float(min(max(progress ?? 0.5, 0), 1))
        config.sunHeight = Float(min(max(height, 0), 1))
        // Warm near sunrise and sunset: the last and first fifth of the day.
        let edge = min(Double(config.sunProgress), 1 - Double(config.sunProgress))
        config.sunWarmth = Float(1 - min(max(edge / 0.2, 0), 1))

        let cloudFactor = Float(1 - min(max(cloudCover, 0), 100) / 100 * 0.8)
        if clearSky && progress != nil {
            // Strongest at midday on clear days, a soft ember at the horizons.
            config.sun = cloudFactor * (0.3 + 0.7 * config.sunHeight)
        }

        config.moonPhase = Float(MoonPhase.phase(at: date))
        let calm = config.snow == 0 && config.rain == 0 && config.fog < 0.2
        // The moon follows its own day: up from the left at moonrise, over the top, down at moonset.
        // While it's below the horizon these hold a pleasant default for the Clear Night preview.
        let moonPath = MoonPosition.path(at: date, latitude: latitude, longitude: longitude)
        config.moonProgress = Float(moonPath.progress ?? 0.7)
        config.moonHeight = Float(moonPath.progress == nil ? 0.8 : moonPath.height)
        if clearSky && calm && config.daylight < 0.3 {
            let night = 1 - config.daylight / 0.3
            // A faint moon, only while it's actually up; a thin crescent is fainter than a full moon.
            let lit = Float(MoonPhase.illumination(phase: Double(config.moonPhase)))
            let risen: Float = moonPath.progress == nil ? 0 : Float(min(max(moonPath.altitude / 3, 0), 1))
            config.moon = cloudFactor * (0.35 + 0.65 * lit) * risen
            // Stars and a deep-blue glow along the top say "night" even at new moon.
            config.stars = cloudFactor * night
        }
    }

    /// A band of cloud along the top: while it rains or snows (pale for snow, dark for storms), and
    /// on dry days in proportion to the real cloud cover, so an overcast sky looks overcast.
    static func applyClouds(to config: inout SceneConfig, cloudCover: Double = 0) {
        let precipitation = max(config.snow, config.rain)
        guard precipitation > 0.01 else {
            let cover = Float(min(max(cloudCover, 0), 100) / 100)
            guard cover > 0.3 else { return }
            config.clouds = 0.2 + 0.45 * (cover - 0.3) / 0.7
            config.cloudDarkness = 0.12 + 0.18 * cover
            return
        }
        config.clouds = min(1, 0.45 + 0.5 * precipitation + 0.2 * config.storm)
        let rainShare = config.rain / max(config.rain + config.snow, 0.001)
        config.cloudDarkness = min(1, 0.2 + 0.45 * rainShare * (0.4 + 0.6 * config.rainWeight) + 0.4 * config.storm)
    }

    /// The window pane: raindrops bead on it while it rains; frost feathers in from the corners when
    /// it's below freezing.
    static func applyGlass(to config: inout SceneConfig) {
        config.droplets = config.rain > 0.05 ? min(1, 0.3 + 0.7 * config.rain) : 0
        config.frost = min(max((0.5 - config.temperatureCelsius) / 7, 0), 1)
    }

    static func applyAccumulation(to config: inout SceneConfig) {
        config.accumulates = config.snow > 0.05 && config.temperatureCelsius < 3
        if config.snow > 0.05 {
            config.meltRate = 0
        } else if config.temperatureCelsius > 0.5 {
            // Above freezing: a full drift (≈24 pt) sinks away over roughly 6–15 minutes.
            let warmth = min(max(config.temperatureCelsius / 6, 0.4), 2)
            config.meltRate = 0.03 * warmth + 0.02 * config.rain
        } else {
            // Below freezing and dry: it barely settles over hours.
            config.meltRate = 0.001
        }
    }

    static func apply(effects: EffectToggles, to config: SceneConfig) -> SceneConfig {
        var config = config
        if !effects.snow { config.snow = 0 }
        if !effects.rain { config.rain = 0 }
        if !effects.accumulation { config.accumulates = false }
        if !effects.sun { config.sun = 0 }
        if !effects.fog { config.fog = 0 }
        if !effects.snow && !effects.rain { config.clouds = 0 }
        if !effects.lightning { config.storm = 0 }
        if !effects.raindrops || !effects.rain { config.droplets = 0 }
        if !effects.frost { config.frost = 0 }
        return config
    }
}
