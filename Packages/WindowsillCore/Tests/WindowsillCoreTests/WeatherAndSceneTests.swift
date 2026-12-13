import Foundation
import Testing

@testable import WindowsillCore

@Suite("WMO codes")
struct WMOCodeTests {
    @Test(arguments: [
        (0, WeatherCondition.clear), (1, .clear), (2, .partlyCloudy), (3, .overcast), (45, .fog), (48, .fog),
        (51, .drizzle), (55, .drizzle), (56, .freezingRain), (61, .rain), (63, .rain), (65, .heavyRain),
        (66, .freezingRain), (71, .snow), (75, .heavySnow), (77, .snow), (80, .rain), (82, .heavyRain), (85, .snow),
        (86, .heavySnow), (95, .thunderstorm), (99, .thunderstorm), (12_345, .overcast),
    ])
    func mapsEveryCode(code: Int, condition: WeatherCondition) {
        #expect(WMOCode.condition(code: code) == condition)
    }

    @Test func measuredAmountsUpgradeToHeavy() {
        // 2.5 mm in 15 minutes = 10 mm/h: heavy.
        #expect(WMOCode.condition(code: 61, rainMillimetres: 2.5, snowfallCentimetres: 0, hours: 0.25) == .heavyRain)
        #expect(WMOCode.condition(code: 61, rainMillimetres: 0.5, snowfallCentimetres: 0, hours: 0.25) == .rain)
        #expect(WMOCode.condition(code: 71, rainMillimetres: 0, snowfallCentimetres: 1, hours: 0.25) == .heavySnow)
    }
}

@Suite("Open-Meteo")
struct OpenMeteoTests {
    static let sample = """
        {"latitude":59.91,"longitude":10.75,
         "current":{"time":1765440000,"interval":900,"weather_code":73,"temperature_2m":-3.4,"precipitation":0.3,
                    "rain":0.0,"snowfall":0.21,"cloud_cover":100,"wind_speed_10m":14.2,"wind_direction_10m":250,
                    "is_day":1,"visibility":2400},
         "daily":{"time":[1765407600],"sunrise":[1765437900],"sunset":[1765459200]}}
        """

    @Test func coordinatesAreRoundedToTwoDecimals() {
        let coordinate = RoundedCoordinate(latitude: 59.913_868, longitude: 10.752_245)
        #expect(coordinate.latitude == 59.91)
        #expect(coordinate.longitude == 10.75)
        let url = OpenMeteo.forecastURL(for: coordinate).absoluteString
        #expect(url.contains("latitude=59.91&"))
        #expect(url.contains("longitude=10.75&"))
        #expect(!url.contains("59.913"))
        #expect(url.hasPrefix("https://api.open-meteo.com/v1/forecast?"))
    }

    @Test func negativeAndEdgeCoordinates() {
        let coordinate = RoundedCoordinate(latitude: -33.868_8, longitude: 151.209_3)
        #expect(coordinate.latitudeString == "-33.87")
        #expect(RoundedCoordinate(latitude: 95, longitude: -200).latitude == 90)
    }

    @Test func decodesAndMapsASnowyResponse() throws {
        let coordinate = RoundedCoordinate(latitude: 59.91, longitude: 10.75)
        let snapshot = try OpenMeteo.snapshot(
            from: Data(Self.sample.utf8), coordinate: coordinate, locationName: "Oslo",
            fetchedAt: Date(timeIntervalSince1970: 1_765_440_000))
        #expect(snapshot.condition == .snow)
        #expect(snapshot.temperatureCelsius == -3.4)
        #expect(snapshot.windDirectionDegrees == 250)
        #expect(snapshot.isDay)
        #expect(snapshot.sunrise == Date(timeIntervalSince1970: 1_765_437_900))
        #expect(snapshot.locationName == "Oslo")
    }

    @Test func clampsHostileValues() throws {
        let hostile = """
            {"current":{"weather_code":63,"temperature_2m":9999,"rain":-5,"snowfall":1e9,"wind_speed_10m":900,
                        "wind_direction_10m":-40,"cloud_cover":400,"visibility":-1}}
            """
        let snapshot = try OpenMeteo.snapshot(
            from: Data(hostile.utf8), coordinate: RoundedCoordinate(latitude: 0, longitude: 0), locationName: nil,
            fetchedAt: Date())
        #expect(snapshot.temperatureCelsius == 60)
        #expect(snapshot.rainMillimetres == 0)
        #expect(snapshot.snowfallCentimetres == 50)
        #expect(snapshot.windSpeedKilometresPerHour == 250)
        #expect(snapshot.windDirectionDegrees == 0)
        #expect(snapshot.cloudCover == 100)
        #expect(snapshot.visibilityMetres == 0)
    }

    @Test func missingWeatherCodeIsAnError() {
        #expect(throws: OpenMeteo.DecodingFailure.missingCurrentWeather) {
            try OpenMeteo.snapshot(
                from: Data(#"{"current":{}}"#.utf8), coordinate: RoundedCoordinate(latitude: 0, longitude: 0),
                locationName: nil, fetchedAt: Date())
        }
    }

    @Test func decodesCitySearch() throws {
        let json = """
            {"results":[{"id":3143244,"name":"Oslo","latitude":59.91273,"longitude":10.74609,
                         "country":"Norway","admin1":"Oslo"}]}
            """
        let places = try OpenMeteo.places(from: Data(json.utf8))
        #expect(places.count == 1)
        #expect(places[0].detail == "Norway")
        #expect(places[0].coordinate == RoundedCoordinate(latitude: 59.91, longitude: 10.75))
        #expect(try OpenMeteo.places(from: Data("{}".utf8)).isEmpty)
    }

    @Test func citySearchNeedsTwoCharacters() {
        #expect(OpenMeteo.geocodingURL(query: " O ") == nil)
        #expect(OpenMeteo.geocodingURL(query: "Oslo")?.host == "geocoding-api.open-meteo.com")
    }

    @Test func pollingBacksOffAfterFailures() {
        var schedule = PollSchedule()
        #expect(schedule.nextDelay == 15 * 60)
        schedule.recordFailure()
        #expect(schedule.nextDelay == 60)
        schedule.recordFailure()
        schedule.recordFailure()
        #expect(schedule.nextDelay == 4 * 60)
        for _ in 0..<10 { schedule.recordFailure() }
        #expect(schedule.nextDelay == 15 * 60)
        schedule.recordSuccess()
        #expect(schedule.nextDelay == 15 * 60)
        #expect(schedule.consecutiveFailures == 0)
    }
}

@Suite("Scene director")
struct SceneDirectorTests {
    static let noon = Date(timeIntervalSince1970: 1_765_454_400)  // 2025-12-11 12:00 UTC

    func snapshot(
        _ condition: WeatherCondition, rain: Double = 0, snow: Double = 0, wind: Double = 0, direction: Double = 270,
        temperature: Double = 5, fetchedAt: Date = SceneDirectorTests.noon
    ) -> WeatherSnapshot {
        WeatherSnapshot(
            condition: condition, wmoCode: 0, temperatureCelsius: temperature, precipitationMillimetres: rain,
            rainMillimetres: rain, snowfallCentimetres: snow, cloudCover: 50, windSpeedKilometresPerHour: wind,
            windDirectionDegrees: direction, isDay: true, visibilityMetres: 10_000, sunrise: nil, sunset: nil,
            fetchedAt: fetchedAt, coordinate: RoundedCoordinate(latitude: 0, longitude: 0), locationName: nil)
    }

    @Test func drizzleAndDownpourAreClearlyDifferent() {
        let drizzle = SceneDirector.config(for: snapshot(.drizzle, rain: 0.1), effects: .all, date: Self.noon)
        let downpour = SceneDirector.config(for: snapshot(.heavyRain, rain: 4), effects: .all, date: Self.noon)
        #expect(downpour.rain > drizzle.rain * 3)
        #expect(downpour.rainWeight > drizzle.rainWeight + 0.5)
    }

    @Test func westerlyWindBlowsRight() {
        let config = SceneDirector.config(
            for: snapshot(.rain, wind: 40, direction: 270), effects: .all, date: Self.noon)
        #expect(config.wind > 0.7)
        let easterly = SceneDirector.config(
            for: snapshot(.rain, wind: 40, direction: 90), effects: .all, date: Self.noon)
        #expect(easterly.wind < -0.7)
    }

    @Test func snowAccumulatesWhenColdAndMeltsWhenWarm() {
        let snowing = SceneDirector.config(
            for: snapshot(.snow, snow: 0.2, temperature: -2), effects: .all, date: Self.noon)
        #expect(snowing.accumulates)
        #expect(snowing.meltRate == 0)
        let thaw = SceneDirector.config(for: snapshot(.overcast, temperature: 6), effects: .all, date: Self.noon)
        #expect(!thaw.accumulates)
        #expect(thaw.meltRate > 0.01)
        let frozen = SceneDirector.config(for: snapshot(.clear, temperature: -8), effects: .all, date: Self.noon)
        #expect(frozen.meltRate < 0.005)
    }

    @Test func staleDataFadesToCalm() {
        let old = Self.noon.addingTimeInterval(-3 * 60 * 60)
        let config = SceneDirector.config(
            for: snapshot(.heavySnow, snow: 1, temperature: -3, fetchedAt: old), effects: .all, date: Self.noon)
        #expect(config.snow == 0)
        #expect(SceneDirector.freshness(age: 60) == 1)
        #expect(SceneDirector.freshness(age: 2 * 3600 + 15 * 60) == 0.5)
    }

    @Test func effectTogglesSwitchThingsOff() {
        var effects = EffectToggles.all
        effects.snow = false
        effects.accumulation = false
        let config = SceneDirector.config(
            for: snapshot(.heavySnow, snow: 1, temperature: -3), effects: effects, date: Self.noon)
        #expect(config.snow == 0)
        #expect(!config.accumulates)
    }

    @Test func forcedClearNightShowsTheMoon() {
        let config = SceneDirector.config(for: .clear, effects: .all, date: Self.noon, coordinate: nil)
        #expect(config.daylight == 0)
        #expect(config.moon > 0)
        #expect(config.sun == 0)
    }

    @Test func forcedSunShowsAGlowWhateverTheHour() {
        let midnight = Self.noon.addingTimeInterval(12 * 3600)
        let config = SceneDirector.config(for: .sun, effects: .all, date: midnight, coordinate: nil)
        #expect(config.sun > 0.3)
    }

    @Test func forcedStormHasLightningOnlyIfAllowed() {
        var effects = EffectToggles.all
        #expect(SceneDirector.config(for: .storm, effects: effects, date: Self.noon, coordinate: nil).storm == 1)
        effects.lightning = false
        #expect(SceneDirector.config(for: .storm, effects: effects, date: Self.noon, coordinate: nil).storm == 0)
    }

    @Test func transitionsEaseAndFinish() {
        let start = Self.noon
        let transition = SceneTransition(
            from: .calm, to: SceneConfig(snow: 1), start: start, duration: SceneDirector.liveTransition)
        let quarter = transition.value(at: start.addingTimeInterval(11.25)).snow
        let half = transition.value(at: start.addingTimeInterval(22.5)).snow
        #expect(quarter < 0.25)  // eased in: slow start
        #expect(abs(half - 0.5) < 0.001)
        #expect(transition.value(at: start.addingTimeInterval(60)).snow == 1)
        #expect(transition.isFinished(at: start.addingTimeInterval(45)))
    }

    @Test func retargetingStartsFromWhereTheSceneIsNow() {
        var director = SceneDirector(now: Self.noon)
        director.setTarget(SceneConfig(snow: 1), at: Self.noon, duration: 40)
        let midway = Self.noon.addingTimeInterval(20)
        let before = director.current(at: midway).snow
        director.setTarget(SceneConfig(rain: 1), at: midway, duration: 40)
        #expect(abs(director.current(at: midway).snow - before) < 0.0001)  // no jump
        #expect(director.current(at: midway.addingTimeInterval(40)).rain == 1)
    }

    @Test func sameTargetDoesNotRestartTheTransition() {
        var director = SceneDirector(now: Self.noon)
        director.setTarget(SceneConfig(snow: 1), at: Self.noon, duration: 40)
        director.setTarget(SceneConfig(snow: 1), at: Self.noon.addingTimeInterval(30), duration: 40)
        #expect(director.transition.start == Self.noon)
    }
}

@Suite("Sun and moon")
struct SkyTests {
    @Test func equinoxNoonAtTheEquatorIsOverhead() {
        // 2025-03-20 12:07 UTC is close to solar noon at 0°, 0°.
        let date = Date(timeIntervalSince1970: 1_742_472_420)
        let sun = SolarPosition.position(at: date, latitude: 0, longitude: 0)
        #expect(sun.elevation > 85)
        #expect(abs(sun.solarHour - 12) < 0.2)
    }

    @Test func midnightIsDark() {
        let date = Date(timeIntervalSince1970: 1_742_428_800)  // 2025-03-20 00:00 UTC
        #expect(SolarPosition.position(at: date, latitude: 51.5, longitude: 0).elevation < -20)
    }

    @Test func knownFullMoon() {
        // Full moon: 2024-04-23 23:49 UTC.
        let phase = MoonPhase.phase(at: Date(timeIntervalSince1970: 1_713_916_140))
        #expect(abs(phase - 0.5) < 0.03)
        #expect(MoonPhase.illumination(phase: 0.5) > 0.99)
        #expect(MoonPhase.illumination(phase: 0) < 0.01)
    }
}

@Suite("Courtesy")
struct CourtesyTests {
    func decide(_ change: (inout EnvironmentState) -> Void) -> RenderPolicy {
        var state = EnvironmentState()
        change(&state)
        return RenderPolicy.decide(state, batteryFrameRate: 30, lowPowerBehavior: .pause)
    }

    @Test func runsAtFullRateByDefault() {
        #expect(decide { _ in } == .running(fps: 60))
    }

    @Test func pausesWhenNobodyCanSeeIt() {
        #expect(decide { $0.occluded = true } == .paused)
        #expect(decide { $0.frontmostAppIsFullScreen = true } == .paused)
        #expect(decide { $0.screenLocked = true } == .paused)
        #expect(decide { $0.displayAsleep = true } == .paused)
        #expect(decide { $0.visibleFraction = 0.01 } == .paused)
        #expect(decide { $0.userPaused = true } == .paused)
    }

    @Test func batteryCapsTheFrameRate() {
        #expect(decide { $0.onBattery = true } == .running(fps: 30))
        #expect(
            RenderPolicy.decide(
                {
                    var s = EnvironmentState(); s.onBattery = true; return s
                }(), batteryFrameRate: 60,
                lowPowerBehavior: .pause) == .running(fps: 60))
    }

    @Test func lowPowerAndHeatFollowTheSetting() {
        #expect(decide { $0.lowPowerMode = true } == .paused)
        #expect(decide { $0.thermal = .serious } == .paused)
        var state = EnvironmentState()
        state.lowPowerMode = true
        #expect(RenderPolicy.decide(state, batteryFrameRate: 30, lowPowerBehavior: .still) == .still)
        #expect(decide { $0.thermal = .fair } == .running(fps: 30))
    }

    @Test func reduceMotionShowsAStillScene() {
        #expect(decide { $0.reduceMotion = true } == .still)
    }

    @Test func lightningRespectsThePhotosensitivityLimit() {
        var lightning = LightningScheduler(seed: 99)
        var peak: Float = 0
        var time = 0.0
        while time < 30 * 60 {
            peak = max(peak, lightning.brightness(at: time, storm: 1, enabled: true, reduceMotion: false))
            time += 1.0 / 60
        }
        #expect(peak <= LightningScheduler.peakBrightness)
        #expect(peak > 0)
        let starts = lightning.flashStarts
        #expect(starts.count >= 2)
        for (a, b) in zip(starts, starts.dropFirst()) { #expect(b - a >= LightningScheduler.minimumGap) }
    }

    @Test func noLightningWithReduceMotion() {
        var lightning = LightningScheduler(seed: 99)
        var time = 0.0
        while time < 10 * 60 {
            #expect(lightning.brightness(at: time, storm: 1, enabled: true, reduceMotion: true) == 0)
            time += 0.5
        }
    }
}

@Suite("Sun path, stars and clouds")
struct SkyLookTests {
    static let equinoxNoon = Date(timeIntervalSince1970: 1_742_472_420)  // 2025-03-20 12:07 UTC

    @Test func daylightSpanAtTheEquator() throws {
        let span = try #require(SolarPosition.daylightSpan(containing: Self.equinoxNoon, latitude: 0, longitude: 0))
        let hours = span.sunset.timeIntervalSince(span.sunrise) / 3600
        #expect(abs(hours - 12.1) < 0.2)
        #expect(span.noonElevation > 85)
        #expect(abs((span.progress(at: Self.equinoxNoon) ?? 0) - 0.5) < 0.02)
    }

    @Test func polarNightHasNoDaylight() {
        let midwinter = Date(timeIntervalSince1970: 1_766_318_400)  // 2025-12-21 12:00 UTC
        #expect(SolarPosition.daylightSpan(containing: midwinter, latitude: 80, longitude: 0) == nil)
    }

    @Test func sunTravelsFromSunriseToSunset() throws {
        let span = try #require(SolarPosition.daylightSpan(containing: Self.equinoxNoon, latitude: 0, longitude: 0))
        func config(at date: Date) -> SceneConfig {
            var config = SceneConfig()
            SceneDirector.applySky(
                to: &config, date: date, latitude: 0, longitude: 0, isDay: true, cloudCover: 0, clearSky: true)
            return config
        }
        let morning = config(at: span.sunrise.addingTimeInterval(30 * 60))
        let noon = config(at: Self.equinoxNoon)
        let evening = config(at: span.sunset.addingTimeInterval(-30 * 60))
        #expect(morning.sunProgress < 0.1)
        #expect(abs(noon.sunProgress - 0.5) < 0.03)
        #expect(evening.sunProgress > 0.9)
        #expect(noon.sunHeight > 0.95)
        #expect(morning.sunWarmth > 0.5)
        #expect(noon.sunWarmth < 0.1)
        #expect(noon.sun > morning.sun)
        // After sunset: no glow.
        #expect(config(at: span.sunset.addingTimeInterval(3600)).sun == 0)
    }

    @Test func clearNightsShowStars() {
        var config = SceneConfig()
        let midnight = Self.equinoxNoon.addingTimeInterval(12 * 3600)
        SceneDirector.applySky(
            to: &config, date: midnight, latitude: 0, longitude: 0, isDay: false, cloudCover: 0, clearSky: true)
        #expect(config.stars > 0.9)
        var cloudy = SceneConfig()
        SceneDirector.applySky(
            to: &cloudy, date: midnight, latitude: 0, longitude: 0, isDay: false, cloudCover: 0, clearSky: false)
        #expect(cloudy.stars == 0)
    }

    @Test func precipitationBringsCloudsStormsAreDarkest() {
        let date = Self.equinoxNoon
        let snow = SceneDirector.config(for: .snow, effects: .all, date: date, coordinate: nil)
        let rain = SceneDirector.config(for: .rain, effects: .all, date: date, coordinate: nil)
        let storm = SceneDirector.config(for: .storm, effects: .all, date: date, coordinate: nil)
        let sun = SceneDirector.config(for: .sun, effects: .all, date: date, coordinate: nil)
        #expect(snow.clouds > 0.4)
        #expect(sun.clouds == 0)
        #expect(snow.cloudDarkness < rain.cloudDarkness)
        #expect(rain.cloudDarkness < storm.cloudDarkness)
        #expect(storm.clouds > rain.clouds)
    }
}

@Suite("Scene targets")
struct SceneTargetTests {
    @Test func aThawIsNotANoOp() {
        let start = Date(timeIntervalSince1970: 1_765_454_400)
        var director = SceneDirector(now: start)
        director.setTarget(SceneConfig(temperatureCelsius: -2, meltRate: 0.001), at: start, duration: 0)
        // Same sky, but now it's warm and the drift should melt: that must start a transition.
        let changed = director.setTarget(
            SceneConfig(temperatureCelsius: 4, meltRate: 0.05), at: start.addingTimeInterval(60), duration: 45)
        #expect(changed)
        #expect(director.target.meltRate == 0.05)
    }

    @Test func anIdenticalRefreshIsANoOp() {
        let start = Date(timeIntervalSince1970: 1_765_454_400)
        var director = SceneDirector(now: start)
        director.setTarget(SceneConfig(snow: 0.5), at: start, duration: 0)
        #expect(director.setTarget(SceneConfig(snow: 0.5), at: start.addingTimeInterval(60), duration: 45) == false)
    }
}

@Suite("Rounded coordinates when decoding")
struct RoundedCoordinateDecodingTests {
    @Test func decodingStillRounds() throws {
        let json = #"{"latitude":59.913868,"longitude":10.752245}"#
        let coordinate = try JSONDecoder().decode(RoundedCoordinate.self, from: Data(json.utf8))
        #expect(coordinate.latitude == 59.91)
        #expect(coordinate.longitude == 10.75)
    }
}
