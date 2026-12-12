import Foundation
import Testing

@testable import WindowsillCore

@Suite("Weather simulation")
struct SimulationTests {
    static let dock = DockGeometry.placement(
        screenFrame: Rect(x: 0, y: 0, width: 1512, height: 982),
        visibleFrame: Rect(x: 0, y: 70, width: 1512, height: 887))

    func makeSimulation(intensity: Intensity = .medium) -> WeatherSimulation {
        let budget = ParticleBudget.budget(for: intensity, screenWidth: 1512, screenHeight: 982)
        return WeatherSimulation(
            geometry: SimulationGeometry(width: 1512, height: 982, dock: Self.dock), budget: budget,
            maxPileHeight: 24, seed: 42)
    }

    @Test func gpuLayoutsMatchTheShaders() {
        #expect(MemoryLayout<ParticleInstance>.stride == 40)
        #expect(MemoryLayout<PileVertex>.stride == 16)
    }

    @Test func snowStartsWithAFewFlakesAndBuildsUp() {
        var sim = makeSimulation()
        let config = SceneConfig(snow: 0.5, temperatureCelsius: -2, accumulates: true)
        for _ in 0..<30 { sim.step(dt: 1.0 / 60, config: config) }  // half a second
        let early = sim.activeSnowCount
        for _ in 0..<(60 * 60) { sim.step(dt: 1.0 / 60, config: config) }  // a minute
        let later = sim.activeSnowCount
        let target = sim.budget.snow / 2
        #expect(early < target / 4)
        #expect(later > target * 3 / 4)
        #expect(later <= target)
    }

    @Test func noMoreParticlesThanTheBudget() {
        var sim = makeSimulation(intensity: .full)
        let config = SceneConfig(snow: 1, rain: 1, rainWeight: 1, wind: 1, accumulates: false)
        for _ in 0..<(60 * 30) { sim.step(dt: 1.0 / 60, config: config) }
        #expect(sim.activeParticleCount <= sim.budget.total)
        var instances = [ParticleInstance](
            repeating: ParticleInstance(
                position: .zero, size: .zero, direction: SIMD2(0, 1), alpha: 0, kind: 0, softness: 0),
            count: sim.instanceCapacity)
        let written = instances.withUnsafeMutableBufferPointer { sim.writeInstances(into: $0) }
        #expect(written == sim.activeParticleCount)
        #expect(instances[..<written].allSatisfy { $0.direction != .zero })
    }

    @Test func snowPilesUpOnlyWhenItAccumulates() {
        var cold = makeSimulation()
        var warm = makeSimulation()
        let snowing = SceneConfig(snow: 1, temperatureCelsius: -3, accumulates: true)
        var melting = snowing
        melting.accumulates = false
        for _ in 0..<(60 * 120) {
            cold.step(dt: 1.0 / 60, config: snowing)
            warm.step(dt: 1.0 / 60, config: melting)
        }
        #expect(cold.heightfield.maxHeight > 1)
        #expect(warm.heightfield.maxHeight == 0)
    }

    @Test func stoppingSnowLetsFlakesDrainAway() {
        var sim = makeSimulation()
        for _ in 0..<(60 * 40) { sim.step(dt: 1.0 / 60, config: SceneConfig(snow: 0.8)) }
        #expect(sim.activeSnowCount > 0)
        for _ in 0..<(60 * 90) { sim.step(dt: 1.0 / 60, config: SceneConfig(snow: 0)) }
        #expect(sim.activeSnowCount == 0)
    }

    @Test func drizzleAndDownpourLookDifferent() {
        var drizzle = makeSimulation()
        var downpour = makeSimulation()
        for _ in 0..<(60 * 10) {
            drizzle.step(dt: 1.0 / 60, config: SceneConfig(rain: 0.18, rainWeight: 0.1))
            downpour.step(dt: 1.0 / 60, config: SceneConfig(rain: 1, rainWeight: 1))
        }
        #expect(downpour.activeRainCount > drizzle.activeRainCount * 3)
    }

    @Test func pileVerticesFitTheirCapacity() {
        var sim = makeSimulation()
        let config = SceneConfig(snow: 1, temperatureCelsius: -3, accumulates: true)
        sim.setCapSurfaces([WindowCap(id: 1, minX: 200, maxX: 700, top: 300)])
        for _ in 0..<(60 * 60) { sim.step(dt: 1.0 / 60, config: config) }
        var vertices = [PileVertex](
            repeating: PileVertex(position: .zero, v: 0, alpha: 0), count: sim.pileVertexCapacity)
        let written = vertices.withUnsafeMutableBufferPointer { sim.writePileVertices(into: $0) }
        #expect(written > 0)
        #expect(written <= sim.pileVertexCapacity)
        #expect(written % 6 == 0)
    }

    @Test func windowCapsCollectSnowAndKeepItWhileTheWindowStays() {
        var sim = makeSimulation(intensity: .full)
        let cap = WindowCap(id: 1, minX: 100, maxX: 1400, top: 400)
        sim.setCapSurfaces([cap])
        let config = SceneConfig(snow: 1, temperatureCelsius: -3, accumulates: true)
        for _ in 0..<(60 * 90) { sim.step(dt: 1.0 / 60, config: config) }
        let settled = sim.caps.first?.heights.max() ?? 0
        #expect(settled > 0)
        sim.setCapSurfaces([cap])
        #expect((sim.caps.first?.heights.max() ?? 0) == settled)
        // The window moved: its cap starts over.
        sim.setCapSurfaces([WindowCap(id: 1, minX: 150, maxX: 1400, top: 400)])
        #expect((sim.caps.first?.heights.max() ?? 0) == 0)
    }

    @Test func budgetsScaleWithScreenAreaWithinLimits() {
        let small = ParticleBudget.budget(for: .subtle, screenWidth: 1280, screenHeight: 800)
        let reference = ParticleBudget.budget(for: .subtle, screenWidth: 1512, screenHeight: 982)
        let huge = ParticleBudget.budget(for: .subtle, screenWidth: 6016, screenHeight: 3384)
        #expect(small.snow < reference.snow)
        #expect(reference.snow == 350)
        #expect(huge.snow == 700)
        #expect(ParticleBudget.base(for: .full).snow > ParticleBudget.base(for: .medium).snow)
    }
}
