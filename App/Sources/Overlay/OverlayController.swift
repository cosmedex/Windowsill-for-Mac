import AppKit
import WindowsillCore

/// Owns one overlay window per display and keeps them in step with displays, the Dock, settings
/// and the environment.
@MainActor
final class OverlayController: NSObject {
    private struct DisplayScene {
        let uuid: String
        var displayID: CGDirectDisplayID
        let window: OverlayWindow
        var dock: DockPlacement
        var intensity: Intensity
    }

    private let settings: AppSettings
    private let environment: EnvironmentMonitor
    private weak var host: SceneHost?
    private let resources = RenderResources()
    private var scenes: [String: DisplayScene] = [:]
    private var refreshTimer: Timer?
    private var refreshTicks = 0
    /// Window frames last turned into snow caps, per display, so caps are rebuilt only on change.
    private var capFrames: [CGDirectDisplayID: [WindowFrame]] = [:]
    private var cpu = CPUUsage()
    private var savedPiles: [String: StateStore.SavedPile] = StateStore.loadPiles()

    init(settings: AppSettings, environment: EnvironmentMonitor, host: SceneHost) {
        self.settings = settings
        self.environment = environment
        self.host = host
        super.init()
    }

    func start() {
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification,
            object: nil)
        rebuild()
        // Picks up Dock moves and resizes (which don't always post a screen change), keeps the
        // debug overlay's CPU figure fresh, and saves the settled snow now and then.
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.periodicRefresh() }
        }
    }

    private func periodicRefresh() {
        refreshTicks += 1
        refreshGeometry()
        // Re-check pause rules (occlusion included) so stale state after sleep heals on its own.
        refreshPolicies()
        cpu.sample()
        updateDebugOverlays()
        if refreshTicks % 60 == 0 { savePiles() }  // every 5 minutes
    }

    @objc private func screensChanged() {
        rebuild()
    }

    // MARK: - Windows

    /// Creates, updates and removes windows to match the connected displays and settings.
    func rebuild() {
        var seen = Set<String>()
        for screen in NSScreen.screens {
            guard let uuid = screen.displayUUID, let displayID = screen.displayID,
                settings.isDisplayEnabled(uuid)
            else { continue }
            seen.insert(uuid)
            if var scene = scenes[uuid] {
                scene.displayID = displayID
                scene.window.setFrame(screen.frame, display: false)
                scenes[uuid] = scene
            } else {
                scenes[uuid] = makeScene(for: screen, uuid: uuid, displayID: displayID)
            }
        }
        for (uuid, scene) in scenes where !seen.contains(uuid) {
            savePile(of: scene)
            scene.window.sceneView.policy = .paused
            scene.window.orderOut(nil)
            scenes[uuid] = nil
        }
        refreshGeometry()
        applySettings()
    }

    private func makeScene(for screen: NSScreen, uuid: String, displayID: CGDirectDisplayID) -> DisplayScene {
        let dock = Self.dockPlacement(for: screen)
        let simulation = makeSimulation(size: screen.frame.size, dock: dock, intensity: settings.intensity)
        let view = SceneView(
            frame: NSRect(origin: .zero, size: screen.frame.size), resources: resources, simulation: simulation)
        view.host = host
        // A drift from a long time ago would pop in out of season: only restore recent snow.
        if let saved = savedPiles[uuid], saved.dockEdge == dock.edge.rawValue,
            abs(saved.width - Float(screen.frame.width)) < 1, Date().timeIntervalSince(saved.savedAt) < 24 * 3600
        {
            view.restorePile(saved.heights)
        }
        // Screenshots and demos: `-demo.fullDrift YES` starts with a settled drift.
        if UserDefaults.standard.bool(forKey: "demo.fullDrift") {
            view.fillPile(fraction: 0.85)
        }
        let window = OverlayWindow(screen: screen, sceneView: view)
        window.apply(layerMode: settings.layerMode)
        NotificationCenter.default.addObserver(
            self, selector: #selector(occlusionChanged), name: NSWindow.didChangeOcclusionStateNotification,
            object: window)
        view.onStats = { [weak window] stats in
            window?.debugView.stats = stats
        }
        window.orderFront(nil)
        return DisplayScene(uuid: uuid, displayID: displayID, window: window, dock: dock, intensity: settings.intensity)
    }

    private func makeSimulation(size: NSSize, dock: DockPlacement, intensity: Intensity) -> WeatherSimulation {
        let budget = ParticleBudget.budget(
            for: intensity, screenWidth: Double(size.width), screenHeight: Double(size.height))
        return WeatherSimulation(
            geometry: SimulationGeometry(width: Float(size.width), height: Float(size.height), dock: dock),
            budget: budget, maxPileHeight: Self.maxPileHeight(for: intensity),
            seed: UInt64.random(in: 1...UInt64.max))
    }

    static func maxPileHeight(for intensity: Intensity) -> Float {
        switch intensity {
        case .subtle: 16
        case .medium: 22
        case .full: 28
        }
    }

    static func dockPlacement(for screen: NSScreen) -> DockPlacement {
        DockGeometry.placement(
            screenFrame: Rect(screen.frame), visibleFrame: Rect(screen.visibleFrame), hints: DockPreferences.hints())
    }

    private func refreshGeometry() {
        for screen in NSScreen.screens {
            guard let uuid = screen.displayUUID, var scene = scenes[uuid] else { continue }
            let dock = Self.dockPlacement(for: screen)
            let geometry = SimulationGeometry(
                width: Float(screen.frame.width), height: Float(screen.frame.height), dock: dock)
            scene.window.sceneView.updateGeometry(geometry, maxPileHeight: Self.maxPileHeight(for: scene.intensity))
            if scene.window.frame != screen.frame { scene.window.setFrame(screen.frame, display: false) }
            scene.dock = dock
            scenes[uuid] = scene
            scene.window.debugView.dock = dock
        }
    }

    // MARK: - Settings and policy

    /// Applies layer mode, intensity, privacy and debug settings to every window.
    func applySettings() {
        environment.tracksWindowFrames = settings.layerMode == .overlay
        for (uuid, var scene) in scenes {
            let window = scene.window
            window.apply(layerMode: settings.layerMode)
            window.sharingType = settings.hidesFromScreenCapture ? .none : .readOnly
            window.debugView.isHidden = !settings.showsDebugOverlay
            window.debugView.layerMode = settings.layerMode
            if scene.intensity != settings.intensity {
                let size = window.frame.size
                window.sceneView.replaceSimulation(
                    makeSimulation(size: size, dock: scene.dock, intensity: settings.intensity))
                scene.intensity = settings.intensity
                scenes[uuid] = scene
            }
        }
        refreshPolicies()
    }

    /// Recomputes each display's render policy and window-top snow surfaces.
    func refreshPolicies() {
        let desktopMode = settings.layerMode == .desktop
        for scene in scenes.values {
            let window = scene.window
            let occluded = !window.occlusionState.contains(.visible)
            let state = environment.state(for: scene.displayID, occluded: occluded, desktopMode: desktopMode)
            window.sceneView.policy = RenderPolicy.decide(
                state, batteryFrameRate: settings.batteryFrameRate.rawValue,
                lowPowerBehavior: settings.lowPowerBehavior)
            window.debugView.visibleFraction = state.visibleFraction

            // Snow settles on window tops only in Overlay mode.
            let frames = desktopMode ? [] : environment.windowsByDisplay[scene.displayID]?.frames ?? []
            if capFrames[scene.displayID] != frames {
                capFrames[scene.displayID] = frames
                let size = window.frame.size
                window.sceneView.setCapSurfaces(
                    WindowCapLayout.caps(windows: frames, screenWidth: size.width, screenHeight: size.height))
            }
        }
    }

    @objc private func occlusionChanged() {
        refreshPolicies()
    }

    /// The scene's target changed: wake displays that went idle.
    func wakeAll() {
        for scene in scenes.values { scene.window.sceneView.wake() }
    }

    /// Snow "spills" out of a closing window onto every display it overlapped. `frame` is in
    /// AppKit screen coordinates (origin bottom-left of the main display).
    func spillSnow(from frame: CGRect) {
        for scene in scenes.values {
            let screenFrame = scene.window.frame
            let overlap = frame.intersection(screenFrame)
            guard !overlap.isNull, overlap.width > 1, overlap.height > 1 else { continue }
            // To the view's top-left points.
            let local = CGRect(
                x: overlap.minX - screenFrame.minX, y: screenFrame.maxY - overlap.maxY, width: overlap.width,
                height: overlap.height)
            let count = Int(min(max(local.width * local.height / 900, 40), 260))
            scene.window.sceneView.scatterSnow(in: local, count: count)
        }
    }

    func clearSettledSnow() {
        for scene in scenes.values { scene.window.sceneView.clearPile() }
        savedPiles = [:]
        StateStore.savePiles([:])
    }

    private func updateDebugOverlays() {
        guard settings.showsDebugOverlay else { return }
        let condition = host?.debugCondition ?? ""
        for scene in scenes.values {
            scene.window.debugView.cpuPercent = cpu.percent
            scene.window.debugView.condition = condition
        }
    }

    /// A summary of every display for Copy Diagnostics.
    var diagnostics: String {
        scenes.values.map { scene in
            let stats = scene.window.sceneView.stats
            let size = scene.window.frame.size
            return String(
                format: "display %.0f×%.0f: %@, %.0f fps, %d particles, dock %@, pile %.1f pt", size.width, size.height,
                "\(stats.policy)", stats.framesPerSecond, stats.particles, scene.dock.edge.rawValue, stats.pileHeight)
        }.joined(separator: "\n")
    }

    // MARK: - Persisting settled snow

    func savePiles() {
        for scene in scenes.values { savePile(of: scene) }
        StateStore.savePiles(savedPiles)
    }

    private func savePile(of scene: DisplayScene) {
        let field = scene.window.sceneView.simulation.heightfield
        savedPiles[scene.uuid] = StateStore.SavedPile(
            width: field.width, dockEdge: scene.dock.edge.rawValue, heights: field.heights, savedAt: Date())
    }
}

extension Rect {
    init(_ rect: CGRect) {
        self.init(x: rect.origin.x, y: rect.origin.y, width: rect.width, height: rect.height)
    }
}
