import Foundation
import Testing

@testable import WindowsillCore

@Suite("Glass, frost and cloud cover")
struct GlassAndSkyTests {
    static let noon = Date(timeIntervalSince1970: 1_765_454_400)

    func snapshot(_ condition: WeatherCondition, rain: Double = 0, temperature: Double = 5, cover: Double = 50)
        -> WeatherSnapshot
    {
        WeatherSnapshot(
            condition: condition, wmoCode: 0, temperatureCelsius: temperature, precipitationMillimetres: rain,
            rainMillimetres: rain, snowfallCentimetres: 0, cloudCover: cover, windSpeedKilometresPerHour: 0,
            windDirectionDegrees: 270, isDay: true, visibilityMetres: 10_000, sunrise: nil, sunset: nil,
            fetchedAt: Self.noon, coordinate: RoundedCoordinate(latitude: 0, longitude: 0), locationName: nil)
    }

    @Test func raindropsBeadOnlyWhileItRains() {
        let rain = SceneDirector.config(for: snapshot(.rain, rain: 1), effects: .all, date: Self.noon)
        let dry = SceneDirector.config(for: snapshot(.overcast), effects: .all, date: Self.noon)
        #expect(rain.droplets > 0.3)
        #expect(dry.droplets == 0)
        var noDrops = EffectToggles.all
        noDrops.raindrops = false
        #expect(SceneDirector.config(for: snapshot(.rain, rain: 1), effects: noDrops, date: Self.noon).droplets == 0)
    }

    @Test func frostGrowsAsItGetsColder() {
        let mild = SceneDirector.config(for: snapshot(.clear, temperature: 4), effects: .all, date: Self.noon)
        let cold = SceneDirector.config(for: snapshot(.clear, temperature: -2), effects: .all, date: Self.noon)
        let bitter = SceneDirector.config(for: snapshot(.clear, temperature: -12), effects: .all, date: Self.noon)
        #expect(mild.frost == 0)
        #expect(cold.frost > 0.2)
        #expect(bitter.frost == 1)
        var noFrost = EffectToggles.all
        noFrost.frost = false
        #expect(
            SceneDirector.config(for: snapshot(.clear, temperature: -12), effects: noFrost, date: Self.noon).frost == 0)
    }

    @Test func overcastSkiesShowCloudEvenWhenDry() {
        let overcast = SceneDirector.config(
            for: snapshot(.overcast, cover: 100), effects: .all, date: Self.noon)
        let clear = SceneDirector.config(for: snapshot(.clear, cover: 5), effects: .all, date: Self.noon)
        #expect(overcast.clouds > 0.5)
        #expect(clear.clouds == 0)
    }

    @Test func newFieldsCountAsAChange() {
        var director = SceneDirector()
        director.setTarget(SceneConfig(), at: Self.noon, duration: 1)
        let frostChanged = director.setTarget(SceneConfig(frost: 0.5), at: Self.noon, duration: 1)
        let dropsChanged = director.setTarget(SceneConfig(droplets: 0.5, frost: 0.5), at: Self.noon, duration: 1)
        #expect(frostChanged)
        #expect(dropsChanged)
    }
}

@Suite("Raindrops on the glass")
struct RaindropTests {
    static let dock = DockGeometry.placement(
        screenFrame: Rect(x: 0, y: 0, width: 1512, height: 982),
        visibleFrame: Rect(x: 0, y: 70, width: 1512, height: 887))

    func makeSimulation() -> WeatherSimulation {
        WeatherSimulation(
            geometry: SimulationGeometry(width: 1512, height: 982, dock: Self.dock),
            budget: ParticleBudget.budget(for: .medium, screenWidth: 1512, screenHeight: 982), maxPileHeight: 24,
            seed: 7)
    }

    @Test func dropsGatherInRainAndDryAfterwards() {
        var sim = makeSimulation()
        let raining = SceneConfig(rain: 0.6, droplets: 0.7)
        for _ in 0..<(60 * 20) { sim.step(dt: 1.0 / 60, config: raining) }
        #expect(sim.activeBeadCount > 10)
        #expect(sim.activeBeadCount <= sim.budget.beads)

        for _ in 0..<(60 * 60) { sim.step(dt: 1.0 / 60, config: SceneConfig()) }
        #expect(sim.activeBeadCount == 0)
    }

    @Test func dropsAreDrawnAsTheirOwnKind() {
        var sim = makeSimulation()
        for _ in 0..<(60 * 10) { sim.step(dt: 1.0 / 60, config: SceneConfig(droplets: 1)) }
        var buffer = [ParticleInstance](
            repeating: ParticleInstance(
                position: .zero, size: .zero, direction: SIMD2(0, 1), alpha: 0, kind: 0, softness: 0),
            count: sim.instanceCapacity)
        let written = buffer.withUnsafeMutableBufferPointer { sim.writeInstances(into: $0, intensity: 1) }
        #expect(written > 0)
        #expect(buffer.prefix(written).allSatisfy { $0.kind == 2 })
    }
}

@Suite("Natural drift")
struct NaturalDriftTests {
    @Test func catchmentVariesButStaysGentle() {
        let samples = stride(from: Float(0), to: 1_500, by: 4).map { Heightfield.catchment(x: $0) }
        #expect(samples.min()! > 0.65)
        #expect(samples.max()! < 1.35)
        #expect(samples.max()! - samples.min()! > 0.3)
    }

    @Test func steadySnowBuildsAnUnevenCrest() {
        let dock = DockGeometry.placement(
            screenFrame: Rect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: Rect(x: 0, y: 70, width: 1512, height: 887))
        var field = Heightfield(width: 1512)
        field.configure(dock: dock, screenWidth: 1512, maxVisibleHeight: 24)
        for i in 0..<200_000 {
            field.deposit(atX: Float((i &* 7_919) % 1_512), amount: 0.02)
            if i % 100 == 0 { field.relax() }
        }
        // Inside the Dock span, the surface isn't flat.
        let middle = field.heights[(field.count / 2 - 40)...(field.count / 2 + 40)]
        #expect(middle.max()! - middle.min()! > 0.5)
    }
}

@Suite("Weather sentence")
struct WeatherSentenceTests {
    @Test func readsNaturally() {
        #expect(
            WeatherSentence.make(condition: .snow, temperature: "\u{2212}2°", place: "Oslo")
                == "It’s \u{2212}2° and snowing in Oslo.")
        #expect(WeatherSentence.make(condition: .fog, temperature: nil, place: nil) == "It’s foggy.")
        #expect(WeatherSentence.make(condition: .clear, temperature: "12°", place: "") == "It’s 12° and clear.")
    }
}

@Suite("Moon path")
struct MoonPathTests {
    // Full moon of 25 January 2024, seen from London.
    func at(_ day: Int, _ hour: Int) -> Date {
        var components = DateComponents(year: 2024, month: 1, day: day, hour: hour)
        components.timeZone = TimeZone(identifier: "UTC")
        return Calendar(identifier: .gregorian).date(from: components)!
    }

    @Test func aFullMoonRisesAtDuskAndIsHighAtMidnight() {
        let dusk = MoonPosition.path(at: at(25, 17), latitude: 51.5, longitude: 0)
        let midnight = MoonPosition.path(at: at(26, 0), latitude: 51.5, longitude: 0)
        let morning = MoonPosition.path(at: at(26, 7), latitude: 51.5, longitude: 0)
        let noon = MoonPosition.path(at: at(26, 12), latitude: 51.5, longitude: 0)
        #expect((dusk.progress ?? 1) < 0.15)
        #expect(abs((midnight.progress ?? 0) - 0.5) < 0.1)
        #expect(midnight.height > 0.9)
        #expect((morning.progress ?? 0) > 0.8)
        #expect(noon.progress == nil)
    }
}
