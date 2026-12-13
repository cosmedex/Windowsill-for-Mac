import Foundation

/// One particle drawn by the GPU. Layout must match `ParticleInstance` in Shaders.metal
/// (40 bytes, 8-byte aligned); a test checks the stride.
public struct ParticleInstance: Equatable, Sendable {
    /// Centre, in points from the screen's top-left (y down).
    public var position: SIMD2<Float>
    /// Width across the motion, length along it, in points.
    public var size: SIMD2<Float>
    /// Direction of travel (not normalised; never zero).
    public var direction: SIMD2<Float>
    public var alpha: Float
    /// 0 = soft disc (snow, splashes), 1 = streak (rain).
    public var kind: Float
    /// Edge softness of a disc, 0…1.
    public var softness: Float
    public var padding: Float = 0

    public init(
        position: SIMD2<Float>, size: SIMD2<Float>, direction: SIMD2<Float>, alpha: Float, kind: Float,
        softness: Float
    ) {
        self.position = position
        self.size = size
        self.direction = direction
        self.alpha = alpha
        self.kind = kind
        self.softness = softness
    }
}

/// One vertex of settled snow (the Dock pile and window caps). Matches `PileVertex` in Shaders.metal.
public struct PileVertex: Equatable, Sendable {
    public var position: SIMD2<Float>
    /// 0 at the base of the snow, 1 at its (feathered) top.
    public var v: Float
    public var alpha: Float

    public init(position: SIMD2<Float>, v: Float, alpha: Float) {
        self.position = position
        self.v = v
        self.alpha = alpha
    }
}

/// The size of a display and where its Dock is.
public struct SimulationGeometry: Equatable, Sendable {
    public var width: Float
    public var height: Float
    public var dock: DockPlacement

    public init(width: Float, height: Float, dock: DockPlacement) {
        self.width = width
        self.height = height
        self.dock = dock
    }
}

/// Thin snow settling on the top edge of a window (Overlay mode). y is in points from the
/// screen's top (y down).
public struct WindowCap: Equatable, Sendable {
    public var id: Int
    public var minX: Float
    public var maxX: Float
    public var top: Float
    public var heights: [Float]

    public static let columnWidth: Float = 4
    public static let maxHeight: Float = 5
    static let depositWeights: [Float] = [0.25, 0.5, 0.25]

    public init(id: Int, minX: Float, maxX: Float, top: Float) {
        self.id = id
        self.minX = minX
        self.maxX = maxX
        self.top = top
        heights = Array(repeating: 0, count: max(2, Int(((maxX - minX) / Self.columnWidth).rounded(.up)) + 1))
    }

    func height(atX x: Float) -> Float {
        let i = Int(((x - minX) / Self.columnWidth).rounded())
        guard i >= 0, i < heights.count else { return 0 }
        return heights[i]
    }

    mutating func deposit(atX x: Float, amount: Float) {
        let centre = Int(((x - minX) / Self.columnWidth).rounded())
        for (offset, weight) in zip(-1...1, Self.depositWeights) {
            let i = centre + offset
            guard i >= 0, i < heights.count else { continue }
            // Caps stay thinner near a window's corners, where snow would slide off.
            let edge = min(Float(i), Float(heights.count - 1 - i))
            let limit = Self.maxHeight * min(1, 0.3 + edge / 4)
            heights[i] = min(heights[i] + amount * weight, limit)
        }
    }

    mutating func melt(dt: Float, pointsPerSecond: Float) {
        for i in heights.indices { heights[i] = max(0, heights[i] - pointsPerSecond * dt) }
    }

    var isEmpty: Bool { heights.allSatisfy { $0 < 0.05 } }
}

/// The CPU side of one display's weather: snowflakes, raindrops, splashes, and the snow that
/// settles. Particle counts are fixed when the simulation is made; nothing allocates per frame.
///
/// Why the CPU and not a compute shader: at these counts (a few thousand) the update costs
/// microseconds, landing and accumulation stay simple and testable, and energy use is dominated by
/// frame rate and compositing, not this loop. See CLAUDE.md, decision 23.
public struct WeatherSimulation: Sendable {
    struct Particle {
        var x: Float = 0
        var y: Float = 0
        var vx: Float = 0
        var vy: Float = 0
        var depth: Float = 0
        var size: Float = 0
        var phase: Float = 0
        var frequency: Float = 0
        var life: Float = 0
        var active = false
    }

    public private(set) var geometry: SimulationGeometry
    public private(set) var budget: ParticleBudget
    public private(set) var heightfield: Heightfield
    public private(set) var caps: [WindowCap] = []
    public private(set) var time: Double = 0

    private var snow: [Particle]
    private var rain: [Particle]
    private var splashes: [Particle]
    private var rng: SplitMix64
    private var snowSpawnCredit: Float = 0
    private var rainSpawnCredit: Float = 0
    private var rainWeight: Float = 0.5

    /// Snow a single landing flake adds, before sheltering (points of height per point of flake size).
    /// Tuned so steady heavy snow fills the drift behind the Dock in roughly 15–20 minutes.
    public static let depositPerFlakeSize: Float = 0.12

    public init(geometry: SimulationGeometry, budget: ParticleBudget, maxPileHeight: Float, seed: UInt64 = 1) {
        self.geometry = geometry
        self.budget = budget
        rng = SplitMix64(seed: seed)
        snow = Array(repeating: Particle(), count: budget.snow)
        rain = Array(repeating: Particle(), count: budget.rain)
        splashes = Array(repeating: Particle(), count: budget.splashes)
        heightfield = Heightfield(width: geometry.width)
        heightfield.configure(dock: geometry.dock, screenWidth: geometry.width, maxVisibleHeight: maxPileHeight)
    }

    public var activeSnowCount: Int { snow.reduce(0) { $0 + ($1.active ? 1 : 0) } }
    public var activeRainCount: Int { rain.reduce(0) { $0 + ($1.active ? 1 : 0) } }
    public var activeParticleCount: Int {
        activeSnowCount + activeRainCount + splashes.reduce(0) { $0 + ($1.active ? 1 : 0) }
    }
    public var instanceCapacity: Int { budget.total }

    /// Updates screen size or Dock position, keeping settled snow where it still fits.
    public mutating func update(geometry: SimulationGeometry, maxPileHeight: Float) {
        self.geometry = geometry
        heightfield.configure(dock: geometry.dock, screenWidth: geometry.width, maxVisibleHeight: maxPileHeight)
    }

    public mutating func restorePile(heights: [Float]) {
        heightfield.restore(heights: heights)
    }

    public mutating func fillPile(fraction: Float) {
        heightfield.fill(fraction: fraction)
    }

    public mutating func clearPile() {
        heightfield.clear()
        caps.removeAll()
    }

    /// Replaces the windows snow can settle on (Overlay mode). Caps for windows that haven't moved
    /// keep their snow; caps for windows that moved or closed are dropped.
    public mutating func setCapSurfaces(_ surfaces: [WindowCap]) {
        caps = surfaces.map { surface in
            if let existing = caps.first(where: {
                $0.id == surface.id && abs($0.minX - surface.minX) < 1 && abs($0.maxX - surface.maxX) < 1
                    && abs($0.top - surface.top) < 1
            }) {
                return existing
            }
            return surface
        }
    }

    // MARK: - Stepping

    /// Advances the weather by `dt` seconds (clamped, so a long pause doesn't teleport particles).
    public mutating func step(dt rawDt: Float, config: SceneConfig) {
        let dt = min(max(rawDt, 0), 1.0 / 15)
        time += Double(dt)
        let wind = config.wind + gust(config: config)

        stepSnow(dt: dt, config: config, wind: wind)
        stepRain(dt: dt, config: config, wind: wind)
        stepSplashes(dt: dt)

        if !config.accumulates {
            heightfield.melt(dt: dt, pointsPerSecond: config.meltRate)
            for i in caps.indices { caps[i].melt(dt: dt, pointsPerSecond: config.meltRate * 1.5) }
        }
        heightfield.relax()
    }

    /// Smooth, non-repeating wind variation from incommensurate sines.
    func gust(config: SceneConfig) -> Float {
        let t = Float(time)
        let wave = sin(t * 0.21) * 0.5 + sin(t * 0.077 + 1.3) * 0.35 + sin(t * 0.031 + 2.1) * 0.15
        return wave * config.gustiness * 0.35
    }

    private mutating func stepSnow(dt: Float, config: SceneConfig, wind: Float) {
        let width = geometry.width
        let height = geometry.height
        let target = Int(Float(snow.count) * min(max(config.snow, 0), 1))
        var active = activeSnowCount
        // Replenish at the rate flakes leave the screen, so snow builds up from a few flakes
        // instead of appearing as a sheet.
        let averageFall: Float = 40
        snowSpawnCredit += Float(target) * averageFall / max(height, 1) * 1.6 * dt
        let margin = abs(wind) * height * 0.6 + 20

        for i in snow.indices {
            if !snow[i].active {
                if active < target && snowSpawnCredit >= 1 {
                    var fresh = snow[i]
                    spawnSnow(&fresh, width: width, margin: margin, aboveTop: true)
                    snow[i] = fresh
                    snowSpawnCredit -= 1
                    active += 1
                }
                continue
            }
            var p = snow[i]
            let depthScale = 0.35 + 0.65 * p.depth
            let fall = (16 + 42 * p.depth) * (0.9 + 0.2 * config.snow)
            let sway = sin(Float(time) * p.frequency + p.phase) * (5 + 12 * p.depth)
            let targetVX = wind * 70 * depthScale + sway
            p.vx += (targetVX - p.vx) * min(1, dt * 1.4)
            p.vy = fall
            let previousY = p.y
            p.x += p.vx * dt
            p.y += p.vy * dt

            if p.x < -margin { p.x += width + 2 * margin } else if p.x > width + margin { p.x -= width + 2 * margin }

            var finished = p.y > height + p.size
            // Only the nearest layer lands; farther flakes "land" beyond the screen.
            if !finished && p.depth > 0.55 && p.x >= 0 && p.x <= width {
                if let capIndex = capHit(x: p.x, previousY: previousY, y: p.y) {
                    if config.accumulates {
                        caps[capIndex].deposit(atX: p.x, amount: p.size * Self.depositPerFlakeSize * 2)
                    }
                    finished = true
                } else if p.y >= height - heightfield.surface(atX: p.x) {
                    if config.accumulates {
                        heightfield.deposit(atX: p.x, amount: p.size * Self.depositPerFlakeSize)
                    }
                    finished = true
                }
            }
            if finished {
                if active > target {
                    p.active = false
                    active -= 1
                } else {
                    spawnSnow(&p, width: width, margin: margin, aboveTop: true)
                }
            }
            snow[i] = p
        }
        snowSpawnCredit = min(snowSpawnCredit, Float(max(target - active, 0)) + 1)
    }

    private mutating func spawnSnow(_ p: inout Particle, width: Float, margin: Float, aboveTop: Bool) {
        p.active = true
        // Depth skews toward the background: most flakes are small and far, a few large and near.
        let r = rng.nextFloat()
        p.depth = r * r
        p.size = 1.4 + 4.4 * p.depth + rng.nextFloat() * 0.8
        p.x = rng.nextFloat(in: -margin...(width + margin))
        p.y = aboveTop ? -p.size - rng.nextFloat() * 30 : rng.nextFloat() * geometry.height
        p.vx = 0
        p.phase = rng.nextFloat() * 6.283
        p.frequency = rng.nextFloat(in: 0.4...1.3)
    }

    private func capHit(x: Float, previousY: Float, y: Float) -> Int? {
        for (index, cap) in caps.enumerated() where x >= cap.minX && x <= cap.maxX {
            let surface = cap.top - cap.height(atX: x)
            if previousY < surface && y >= surface { return index }
        }
        return nil
    }

    private mutating func stepRain(dt: Float, config: SceneConfig, wind: Float) {
        let width = geometry.width
        let height = geometry.height
        let target = Int(Float(rain.count) * min(max(config.rain, 0), 1))
        var active = activeRainCount
        let weight = config.rainWeight
        rainWeight = weight
        let averageFall: Float = 900 * (0.7 + 0.4 * weight)
        rainSpawnCredit += Float(target) * averageFall / max(height, 1) * 1.3 * dt
        let margin = abs(wind) * height * 0.3 + 20

        for i in rain.indices {
            if !rain[i].active {
                if active < target && rainSpawnCredit >= 1 {
                    var fresh = rain[i]
                    spawnRain(&fresh, width: width, margin: margin)
                    rain[i] = fresh
                    rainSpawnCredit -= 1
                    active += 1
                }
                continue
            }
            var p = rain[i]
            let speed = (620 + 680 * p.depth) * (0.65 + 0.45 * weight)
            p.vy = speed
            p.vx = wind * speed * 0.28
            p.x += p.vx * dt
            p.y += p.vy * dt
            if p.x < -margin { p.x += width + 2 * margin } else if p.x > width + margin { p.x -= width + 2 * margin }

            let length = streakLength(p, weight: weight)
            var finished = p.y - length > height
            if !finished && p.depth > 0.6 && p.x >= 0 && p.x <= width {
                let ground = height - heightfield.surface(atX: p.x)
                if p.y >= ground {
                    // Splashes are used sparingly: only some of the nearest drops make one.
                    if rng.nextFloat() < 0.1 * weight + 0.02 { spawnSplash(x: p.x, y: ground) }
                    finished = true
                }
            }
            if finished {
                if active > target {
                    p.active = false
                    active -= 1
                } else {
                    spawnRain(&p, width: width, margin: margin)
                }
            }
            rain[i] = p
        }
        rainSpawnCredit = min(rainSpawnCredit, Float(max(target - active, 0)) + 1)
    }

    private mutating func spawnRain(_ p: inout Particle, width: Float, margin: Float) {
        p.active = true
        let r = rng.nextFloat()
        p.depth = r * r
        p.size = 0.9 + 1.0 * p.depth
        p.x = rng.nextFloat(in: -margin...(width + margin))
        p.y = -rng.nextFloat() * 120 - 20
    }

    func streakLength(_ p: Particle, weight: Float) -> Float {
        // About 22 ms of motion blur.
        let speed = (p.vx * p.vx + p.vy * p.vy).squareRoot()
        return min(max(speed * 0.022 * (0.6 + 0.6 * weight), 6), 42)
    }

    private mutating func spawnSplash(x: Float, y: Float) {
        var made = 0
        for i in splashes.indices where !splashes[i].active {
            splashes[i] = Particle(
                x: x, y: y - 1, vx: rng.nextFloat(in: -45...45), vy: rng.nextFloat(in: -130 ... -60), depth: 1,
                size: rng.nextFloat(in: 1.0...1.8), phase: 0, frequency: 0, life: rng.nextFloat(in: 0.22...0.38),
                active: true)
            made += 1
            if made == 2 { return }
        }
    }

    private mutating func stepSplashes(dt: Float) {
        for i in splashes.indices where splashes[i].active {
            splashes[i].vy += 900 * dt
            splashes[i].x += splashes[i].vx * dt
            splashes[i].y += splashes[i].vy * dt
            splashes[i].life -= dt
            if splashes[i].life <= 0 { splashes[i].active = false }
        }
    }

    // MARK: - Output for the GPU

    /// Writes every active particle as an instance. Returns how many were written.
    public func writeInstances(into buffer: UnsafeMutableBufferPointer<ParticleInstance>, intensity: Float = 1) -> Int {
        var n = 0
        for p in snow where p.active {
            guard n < buffer.count else { return n }
            buffer[n] = ParticleInstance(
                position: SIMD2(p.x, p.y), size: SIMD2(p.size, p.size), direction: SIMD2(0, 1),
                alpha: (0.32 + 0.6 * p.depth) * intensity, kind: 0, softness: 0.25 + 0.55 * (1 - p.depth))
            n += 1
        }
        for p in rain where p.active {
            guard n < buffer.count else { return n }
            let length = streakLength(p, weight: rainWeight)
            buffer[n] = ParticleInstance(
                position: SIMD2(p.x, p.y - length / 2), size: SIMD2(p.size, length),
                direction: SIMD2(p.vx, max(p.vy, 1)), alpha: (0.22 + 0.42 * p.depth) * intensity, kind: 1,
                softness: 0)
            n += 1
        }
        for p in splashes where p.active {
            guard n < buffer.count else { return n }
            buffer[n] = ParticleInstance(
                position: SIMD2(p.x, p.y), size: SIMD2(p.size, p.size), direction: SIMD2(0, 1),
                alpha: min(1, p.life * 4) * 0.45 * intensity, kind: 0, softness: 0.3)
            n += 1
        }
        return n
    }

    /// The most vertices `writePileVertices` can produce.
    public var pileVertexCapacity: Int {
        (heightfield.count - 1) * 6 + caps.reduce(0) { $0 + ($1.heights.count - 1) * 6 }
    }

    /// Writes the settled snow (Dock pile, then window caps) as triangles. Returns the vertex count.
    public func writePileVertices(into buffer: UnsafeMutableBufferPointer<PileVertex>) -> Int {
        var n = 0
        let height = geometry.height
        let feather: Float = 1.5

        func quad(x0: Float, base0: Float, h0: Float, x1: Float, base1: Float, h1: Float) {
            guard n + 6 <= buffer.count, h0 > 0.05 || h1 > 0.05 else { return }
            let a0 = min(1, h0 / 1.5)
            let a1 = min(1, h1 / 1.5)
            let bottomLeft = PileVertex(position: SIMD2(x0, base0), v: 0, alpha: a0)
            let topLeft = PileVertex(position: SIMD2(x0, base0 - h0 - feather), v: 1, alpha: a0)
            let bottomRight = PileVertex(position: SIMD2(x1, base1), v: 0, alpha: a1)
            let topRight = PileVertex(position: SIMD2(x1, base1 - h1 - feather), v: 1, alpha: a1)
            buffer[n] = bottomLeft
            buffer[n + 1] = topLeft
            buffer[n + 2] = bottomRight
            buffer[n + 3] = topLeft
            buffer[n + 4] = topRight
            buffer[n + 5] = bottomRight
            n += 6
        }

        let field = heightfield
        for i in 0..<(field.count - 1) {
            quad(
                x0: field.x(ofColumn: i), base0: height - field.baseline[i], h0: field.heights[i],
                x1: field.x(ofColumn: i + 1), base1: height - field.baseline[i + 1], h1: field.heights[i + 1])
        }
        for cap in caps {
            for i in 0..<(cap.heights.count - 1) {
                let x0 = cap.minX + Float(i) * WindowCap.columnWidth
                let x1 = min(cap.maxX, x0 + WindowCap.columnWidth)
                quad(x0: x0, base0: cap.top, h0: cap.heights[i], x1: x1, base1: cap.top, h1: cap.heights[i + 1])
            }
        }
        return n
    }
}
