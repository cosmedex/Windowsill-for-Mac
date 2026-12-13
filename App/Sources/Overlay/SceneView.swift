import AppKit
import QuartzCore
import WindowsillCore

/// What a display's scene asks the app for each frame.
@MainActor
protocol SceneHost: AnyObject {
    func sceneConfig(at date: Date) -> SceneConfig
    /// Lightning brightness for this moment (shared by every display, so flashes stay in sync).
    func flashBrightness(at time: Double, storm: Float) -> Float
    var particleOpacity: Float { get }
    /// Strength of light effects (sun, fog, clouds, night sky) for the intensity tier.
    var lightIntensity: Float { get }
    /// "Snow (chosen by you)", "Rain", … for the debug overlay.
    var debugCondition: String { get }
    /// Whether the scene is mid-transition (and so needs frames even if nothing is falling).
    func isSceneChanging(at date: Date) -> Bool
}

/// How often a scene needs a new frame. Most of the energy is spent here: a scene of slow light
/// (fog drifting, stars twinkling) doesn't need 60 frames a second, and a still one needs none.
enum SceneCadence: Equatable {
    /// Particles, lightning or a transition: the policy's full rate.
    case full
    /// Only slow change (fog, cloud, stars, a melting drift): about 12 fps.
    case gentle
    /// Nothing moves (a settled drift, the sun or moon): draw once and stop until something changes.
    case rest

    static let gentleRate = 12
}

/// Live numbers for the debug overlay.
struct SceneStats {
    var framesPerSecond: Double = 0
    var particles = 0
    var pileHeight: Float = 0
    var policy: RenderPolicy = .paused
    var idle = false
    var cadence: SceneCadence = .full
}

/// One display's weather: a CAMetalLayer driven by a display link, with the simulation that feeds it.
@MainActor
final class SceneView: NSView {
    weak var host: SceneHost?
    private(set) var simulation: WeatherSimulation
    private var renderer: SceneRenderer?
    private var link: CADisplayLink?
    private var lastTimestamp: CFTimeInterval = 0
    private var frameCounter = 0
    private var frameWindowStart: CFTimeInterval = CACurrentMediaTime()
    private(set) var stats = SceneStats()
    /// Called about twice a second with fresh stats (debug overlay).
    var onStats: ((SceneStats) -> Void)?
    private var lastStatsReport: CFTimeInterval = 0

    var policy: RenderPolicy = .paused {
        didSet {
            stats.policy = policy
            if policy != oldValue { applyPolicy() }
        }
    }

    init(frame: NSRect, resources: RenderResources?, simulation: WeatherSimulation) {
        self.simulation = simulation
        super.init(frame: frame)
        if let resources {
            metalLayer.device = resources.device
            renderer = MetalSceneRenderer(resources: resources) { [weak self] in
                guard let self else { return SIMD2(1, 1) }
                return SIMD2(Float(self.bounds.width), Float(self.bounds.height))
            }
        }
        wantsLayer = true
        updateDrawableSize()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// The view's backing layer. Made up front (not in `makeBackingLayer`) so it exists before
    /// AppKit first lays the view out.
    let metalLayer: CAMetalLayer = {
        let layer = CAMetalLayer()
        layer.pixelFormat = .bgra8Unorm  // must match RenderResources.pixelFormat
        layer.isOpaque = false
        layer.framebufferOnly = true
        layer.maximumDrawableCount = 3
        layer.allowsNextDrawableTimeout = true
        layer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        layer.backgroundColor = NSColor.clear.cgColor
        return layer
    }()

    override func makeBackingLayer() -> CALayer {
        metalLayer
    }

    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateDrawableSize()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        updateDrawableSize()
    }

    private func updateDrawableSize() {
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        if metalLayer.contentsScale != scale { metalLayer.contentsScale = scale }
        if metalLayer.drawableSize != size { metalLayer.drawableSize = size }
    }

    /// Replaces the simulation (new display size or intensity tier), keeping the settled snow.
    func replaceSimulation(_ newSimulation: WeatherSimulation) {
        var next = newSimulation
        if simulation.heightfield.count == next.heightfield.count {
            next.restorePile(heights: simulation.heightfield.heights)
        }
        simulation = next
        wake()
    }

    func updateGeometry(_ geometry: SimulationGeometry, maxPileHeight: Float) {
        guard geometry != simulation.geometry else { return }
        simulation.update(geometry: geometry, maxPileHeight: maxPileHeight)
        wake()
    }

    func setCapSurfaces(_ caps: [WindowCap]) {
        simulation.setCapSurfaces(caps)
    }

    func restorePile(_ heights: [Float]) {
        simulation.restorePile(heights: heights)
    }

    func fillPile(fraction: Float) {
        simulation.fillPile(fraction: fraction)
        wake()
    }

    /// Lets flakes fall from a rectangle in this view's coordinates (points, y down).
    func scatterSnow(in rect: CGRect, count: Int) {
        simulation.scatterSnow(
            minX: Float(rect.minX), maxX: Float(rect.maxX), minY: Float(rect.minY), maxY: Float(rect.maxY), count: count
        )
        wake()
    }

    func clearPile() {
        simulation.clearPile()
        wake()
    }

    /// The scene's target changed: redraw a still scene, or restart a running one that went idle.
    /// Paused displays stay untouched (no needless drawable on a locked or sleeping screen).
    func wake() {
        switch policy {
        case .running:
            guard stats.idle else { return }
            stats.idle = false
            applyPolicy()
        case .still:
            if !drawFrame(showsParticles: false) { renderer?.clear(metalLayer) }
        case .paused:
            break
        }
    }

    // MARK: - Policy

    private func applyPolicy() {
        switch policy {
        case .running(let fps):
            if stats.idle { return }
            startLink(fps: fps)
        case .still:
            stopLink()
            // Nothing still to show (no pile, no light): clear rather than freeze the last frame.
            if !drawFrame(showsParticles: false) { renderer?.clear(metalLayer) }
        case .paused:
            stopLink()
            renderer?.clear(metalLayer)
        }
    }

    private func startLink(fps: Int) {
        let rate = Float(fps)
        let range = CAFrameRateRange(minimum: min(rate, 30) / 2, maximum: rate, preferred: rate)
        if let link {
            let current = link.preferredFrameRateRange
            if current.maximum != range.maximum || current.minimum != range.minimum {
                link.preferredFrameRateRange = range
            }
            return
        }
        // A fresh link each time drawing resumes: a paused link can come back stale after the
        // Mac sleeps or displays change, and then never fires.
        let link = displayLink(target: self, selector: #selector(tick(_:)))
        link.preferredFrameRateRange = range
        link.add(to: .main, forMode: .common)
        self.link = link
        lastTimestamp = 0
    }

    private func stopLink() {
        link?.invalidate()
        link = nil
        lastTimestamp = 0
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = link.targetTimestamp
        let dt = lastTimestamp == 0 ? 1.0 / 60 : now - lastTimestamp
        lastTimestamp = now

        guard let host else { return }
        let date = Date()
        let config = host.sceneConfig(at: date)
        simulation.step(dt: Float(dt), config: config)
        let drew = drawFrame(showsParticles: true, config: config)
        countFrame(now: now)

        // Nothing to show at all: clear and stop until the scene's target changes.
        guard drew else {
            stats.idle = true
            stopLink()
            renderer?.clear(metalLayer)
            return
        }
        let cadence = requiredCadence(for: config, at: date)
        stats.cadence = cadence
        guard case .running(let fps) = policy else { return }
        switch cadence {
        case .full: startLink(fps: fps)
        case .gentle: startLink(fps: min(fps, SceneCadence.gentleRate))
        case .rest:
            // The frame just drawn stays on screen; nothing needs redrawing until a wake.
            stats.idle = true
            stopLink()
        }
    }

    private func requiredCadence(for config: SceneConfig, at date: Date) -> SceneCadence {
        if simulation.activeParticleCount > 0 || config.snow > 0.001 || config.rain > 0.001 || config.storm > 0.001
            || host?.isSceneChanging(at: date) == true
        {
            return .full
        }
        let pileChanging = simulation.heightfield.maxHeight > 0.05 && (config.meltRate > 0.002 || config.accumulates)
        if config.fog > 0.001 || config.clouds > 0.001 || config.stars > 0.001 || config.sun > 0.001 || pileChanging {
            return .gentle
        }
        return .rest
    }

    /// Shader time from when the app started, wrapping only after ~11.5 days (a wrap makes slow
    /// drift jump; rarely enough is fine, every 2¾ hours was not).
    private static let epoch = CACurrentMediaTime()

    /// Draws one frame. Returns false when there was nothing to draw at all.
    @discardableResult
    private func drawFrame(showsParticles: Bool, config providedConfig: SceneConfig? = nil) -> Bool {
        guard let host, let renderer else { return false }
        let config = providedConfig ?? host.sceneConfig(at: Date())
        let time = CACurrentMediaTime()
        let flash = showsParticles ? host.flashBrightness(at: time, storm: config.storm) : 0
        let particles = showsParticles ? simulation.activeParticleCount : 0
        let hasPile =
            simulation.heightfield.maxHeight > 0.05 || simulation.caps.contains { $0.heights.contains { $0 > 0.05 } }
        let hasLight =
            config.sun > 0.001 || config.fog > 0.001 || config.moon > 0.001 || config.stars > 0.001
            || config.clouds > 0.001 || config.frost > 0.001 || flash > 0
        let falling =
            showsParticles
            && (config.snow > 0.001 || config.rain > 0.001 || config.storm > 0.001 || config.droplets > 0.001)
        stats.particles = particles
        stats.pileHeight = simulation.heightfield.maxHeight
        if particles == 0 && !hasPile && !hasLight && !falling { return false }

        let frame = FrameParameters(
            config: config, showsParticles: showsParticles, flash: flash,
            time: Float((time - Self.epoch).truncatingRemainder(dividingBy: 1_000_000)),
            particleOpacity: host.particleOpacity, lightIntensity: host.lightIntensity)
        renderer.render(simulation: simulation, frame: frame, to: metalLayer)
        return true
    }

    private func countFrame(now: CFTimeInterval) {
        frameCounter += 1
        let elapsed = now - frameWindowStart
        if elapsed >= 1 {
            stats.framesPerSecond = Double(frameCounter) / elapsed
            frameCounter = 0
            frameWindowStart = now
        }
        if now - lastStatsReport > 0.5 {
            lastStatsReport = now
            onStats?(stats)
        }
    }

}
