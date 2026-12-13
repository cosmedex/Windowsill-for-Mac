import Metal
import QuartzCore
import WindowsillCore
import simd

/// Renders one display's weather with Metal: light (sun, fog, moon, lightning), then settled snow,
/// then particles as instanced quads. CPU-written buffers are triple-buffered so the CPU never
/// writes memory the GPU is still reading.
@MainActor
final class MetalSceneRenderer: SceneRenderer {
    private let resources: RenderResources
    private let inFlight = DispatchSemaphore(value: 3)
    private var particleBuffers: [MTLBuffer] = []
    private var pileBuffers: [MTLBuffer] = []
    private var particleCapacity = 0
    private var pileCapacity = 0
    private var bufferIndex = 0
    private let viewportSize: () -> SIMD2<Float>

    /// - Parameter viewportSize: The view's size in points (the simulation's coordinate space).
    init(resources: RenderResources, viewportSize: @escaping () -> SIMD2<Float>) {
        self.resources = resources
        self.viewportSize = viewportSize
    }

    private func ensureCapacity(particles: Int, pileVertices: Int) {
        let device = resources.device
        if particles > particleCapacity || particleBuffers.isEmpty {
            particleCapacity = max(particles, 1)
            let length = particleCapacity * MemoryLayout<ParticleInstance>.stride
            particleBuffers = (0..<3).compactMap { _ in device.makeBuffer(length: length, options: .storageModeShared) }
        }
        if pileVertices > pileCapacity || pileBuffers.isEmpty {
            // Grow with headroom: window caps come and go.
            pileCapacity = max(pileVertices * 3 / 2, 64)
            let length = pileCapacity * MemoryLayout<PileVertex>.stride
            pileBuffers = (0..<3).compactMap { _ in device.makeBuffer(length: length, options: .storageModeShared) }
        }
    }

    @discardableResult
    func render(simulation: WeatherSimulation, frame: FrameParameters, to layer: CAMetalLayer) -> Bool {
        ensureCapacity(particles: simulation.instanceCapacity, pileVertices: simulation.pileVertexCapacity)
        guard particleBuffers.count == 3, pileBuffers.count == 3 else { return false }

        inFlight.wait()
        guard let drawable = layer.nextDrawable(), let commands = resources.queue.makeCommandBuffer() else {
            inFlight.signal()
            return false
        }
        let semaphore = inFlight
        commands.addCompletedHandler { _ in semaphore.signal() }

        bufferIndex = (bufferIndex + 1) % 3
        let particleBuffer = particleBuffers[bufferIndex]
        let pileBuffer = pileBuffers[bufferIndex]

        let particleCount: Int
        if frame.showsParticles {
            let pointer = particleBuffer.contents().bindMemory(to: ParticleInstance.self, capacity: particleCapacity)
            particleCount = simulation.writeInstances(
                into: UnsafeMutableBufferPointer(start: pointer, count: particleCapacity),
                intensity: frame.particleOpacity)
        } else {
            particleCount = 0
        }
        let pilePointer = pileBuffer.contents().bindMemory(to: PileVertex.self, capacity: pileCapacity)
        let pileCount = simulation.writePileVertices(
            into: UnsafeMutableBufferPointer(start: pilePointer, count: pileCapacity))

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else {
            commands.commit()
            return false
        }

        let size = viewportSize()
        var uniforms = frameUniforms(config: frame.config, viewport: size, time: frame.time)
        var effects = effectUniforms(frame: frame, viewport: size)

        if !effects.isEmpty {
            encoder.setRenderPipelineState(resources.effectsPipeline)
            encoder.setFragmentBytes(&effects, length: MemoryLayout<EffectUniforms>.stride, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        if pileCount > 0 {
            encoder.setRenderPipelineState(resources.pilePipeline)
            encoder.setVertexBuffer(pileBuffer, offset: 0, index: 0)
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<FrameUniforms>.stride, index: 1)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<FrameUniforms>.stride, index: 1)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: pileCount)
        }
        if particleCount > 0 {
            encoder.setRenderPipelineState(resources.particlePipeline)
            encoder.setVertexBuffer(particleBuffer, offset: 0, index: 0)
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<FrameUniforms>.stride, index: 1)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<FrameUniforms>.stride, index: 1)
            encoder.drawPrimitives(
                type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: particleCount)
        }
        encoder.endEncoding()
        commands.present(drawable)
        commands.commit()
        return true
    }

    func clear(_ layer: CAMetalLayer) {
        guard let drawable = layer.nextDrawable(), let commands = resources.queue.makeCommandBuffer() else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        commands.makeRenderCommandEncoder(descriptor: pass)?.endEncoding()
        commands.present(drawable)
        commands.commit()
    }

    // MARK: - Palettes and light

    private func frameUniforms(config: SceneConfig, viewport: SIMD2<Float>, time: Float) -> FrameUniforms {
        // Night: dimmer, cooler snow and rain. Day: near-white snow, pale blue-grey rain.
        let day = config.daylight
        let night = SIMD3<Float>(0.72, 0.79, 0.93)
        let snowDay = SIMD3<Float>(1, 1, 1)
        let snow = night + (snowDay - night) * day
        let rainDay = SIMD3<Float>(0.86, 0.9, 0.96)
        let rainNight = SIMD3<Float>(0.68, 0.74, 0.86)
        let rain = rainNight + (rainDay - rainNight) * day
        return FrameUniforms(
            viewportSize: viewport, time: time, daylight: day, snowTint: SIMD4(snow, 1), rainTint: SIMD4(rain, 1))
    }

    private func effectUniforms(frame: FrameParameters, viewport: SIMD2<Float>) -> EffectUniforms {
        let config = frame.config
        var effects = EffectUniforms()
        effects.viewportSize = viewport
        effects.time = frame.time
        effects.fog = config.fog
        effects.daylight = config.daylight
        effects.flash = frame.flash
        effects.light = frame.lightIntensity
        effects.clouds = config.clouds
        effects.cloudDarkness = config.cloudDarkness
        effects.wind = config.wind
        effects.stars = config.stars
        effects.frost = config.frost

        if config.sun > 0.001 {
            // Morning bottom-left, noon top-centre, evening bottom-right; higher when the sun is higher.
            let width = viewport.x
            let height = viewport.y
            let fromBottom = -0.15 * height + config.sunHeight * 1.2 * height
            effects.sunCenter = SIMD2(config.sunProgress * width, height - fromBottom)
            effects.sunRadius = max(width, height) * 0.6
            // Golden at midday, amber near sunrise and sunset. Saturated on purpose: a pale glow
            // over a dark wallpaper reads as grey haze rather than sunlight.
            let midday = SIMD3<Float>(1.0, 0.8, 0.5)
            let low = SIMD3<Float>(1.0, 0.56, 0.3)
            let color = midday + (low - midday) * config.sunWarmth
            effects.sunColor = SIMD4(color, 1)
            effects.sunIntensity = min(config.sun * 0.18 * frame.lightIntensity, 0.36)
            // Shafts show best when the sun is low and the air hazy; never at full midday glare.
            effects.beams = min(config.sun * (0.05 + 0.07 * config.sunWarmth) * frame.lightIntensity, 0.14)
        }

        if config.moon > 0.001 {
            effects.moonVisible = min(1, config.moon * (1 - config.daylight) * frame.lightIntensity)
            effects.moonPhase = config.moonPhase
            effects.moonRadius = 16
            // Rises at the left, crosses the top, sets at the right, staying in the upper part of
            // the screen where the sky would be.
            let x = viewport.x * (0.06 + 0.88 * config.moonProgress)
            let y = viewport.y * (0.5 - 0.4 * config.moonHeight)
            effects.moonCenter = SIMD2(x, max(64, y))
        }
        return effects
    }
}
