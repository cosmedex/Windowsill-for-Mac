import Metal
import QuartzCore
import WindowsillCore

/// What one frame should show.
struct FrameParameters {
    var config: SceneConfig
    /// False for the still (Reduce Motion / Low Power) scene: settled snow and light, no falling particles.
    var showsParticles: Bool
    /// Lightning brightness to add, 0…0.07.
    var flash: Float
    /// Seconds, for slow drift (fog).
    var time: Float
    /// Overall particle opacity for the intensity tier.
    var particleOpacity: Float
    /// How strong light effects are for the intensity tier (sun, fog, clouds, night sky).
    var lightIntensity: Float
}

/// Draws a display's weather. The Metal implementation is the only one; the protocol keeps the
/// rest of the app independent of it, so it can be swapped or stubbed.
@MainActor
protocol SceneRenderer: AnyObject {
    /// Draws one frame. Returns false if no drawable was available.
    @discardableResult
    func render(simulation: WeatherSimulation, frame: FrameParameters, to layer: CAMetalLayer) -> Bool
    /// Clears the window to fully transparent.
    func clear(_ layer: CAMetalLayer)
}

/// Uniforms shared by the particle and pile passes. Must match `FrameUniforms` in Shaders.metal.
struct FrameUniforms {
    var viewportSize: SIMD2<Float>
    var time: Float
    var daylight: Float
    var snowTint: SIMD4<Float>
    var rainTint: SIMD4<Float>
}

/// Uniforms for the full-screen light pass. Must match `EffectUniforms` in Shaders.metal.
struct EffectUniforms {
    var viewportSize: SIMD2<Float> = .zero
    var time: Float = 0
    var fog: Float = 0
    var sunCenter: SIMD2<Float> = .zero
    var sunRadius: Float = 1
    var sunIntensity: Float = 0
    var sunColor: SIMD4<Float> = .zero
    var flash: Float = 0
    var moonVisible: Float = 0
    var moonPhase: Float = 0
    var moonRadius: Float = 18
    var moonCenter: SIMD2<Float> = .zero
    var daylight: Float = 1
    var light: Float = 1
    var clouds: Float = 0
    var cloudDarkness: Float = 0
    var wind: Float = 0
    var stars: Float = 0
    var frost: Float = 0
    var beams: Float = 0
    var padding0: Float = 0
    var padding1: Float = 0

    var isEmpty: Bool {
        fog < 0.001 && sunIntensity < 0.001 && moonVisible < 0.001 && flash <= 0 && clouds < 0.001 && stars < 0.001
            && frost < 0.001
    }
}

/// Device-wide Metal objects, shared by every display's renderer.
@MainActor
final class RenderResources {
    let device: MTLDevice
    let queue: MTLCommandQueue
    let particlePipeline: MTLRenderPipelineState
    let pilePipeline: MTLRenderPipelineState
    let effectsPipeline: MTLRenderPipelineState

    static let pixelFormat: MTLPixelFormat = .bgra8Unorm

    init?() {
        // The Swift structs must lay out exactly like their Metal twins in Shaders.metal.
        assert(MemoryLayout<FrameUniforms>.stride == 48, "FrameUniforms no longer matches Shaders.metal")
        assert(MemoryLayout<EffectUniforms>.stride == 112, "EffectUniforms no longer matches Shaders.metal")
        guard
            let device = MTLCreateSystemDefaultDevice(),
            let queue = device.makeCommandQueue(),
            let library = device.makeDefaultLibrary()
        else { return nil }

        func pipeline(_ vertex: String, _ fragment: String) -> MTLRenderPipelineState? {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: vertex)
            descriptor.fragmentFunction = library.makeFunction(name: fragment)
            let attachment = descriptor.colorAttachments[0]!
            attachment.pixelFormat = Self.pixelFormat
            attachment.isBlendingEnabled = true
            attachment.rgbBlendOperation = .add
            attachment.alphaBlendOperation = .add
            attachment.sourceRGBBlendFactor = .one
            attachment.sourceAlphaBlendFactor = .one
            attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
            attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            return try? device.makeRenderPipelineState(descriptor: descriptor)
        }

        guard
            let particles = pipeline("particle_vertex", "particle_fragment"),
            let pile = pipeline("pile_vertex", "pile_fragment"),
            let effects = pipeline("effects_vertex", "effects_fragment")
        else { return nil }

        self.device = device
        self.queue = queue
        particlePipeline = particles
        pilePipeline = pile
        effectsPipeline = effects
    }
}
