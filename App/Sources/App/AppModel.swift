import AppKit
import Foundation
import Observation
import QuartzCore
import WindowsillCore

/// App-wide state and coordination: weather, location, the scene, the overlay windows, and what
/// the menu bar shows. Owned by `AppDelegate`.
@MainActor
@Observable
final class AppModel {
    let settings: AppSettings

    /// The latest live weather (fresh, or restored from the cache at launch).
    private(set) var liveSnapshot: WeatherSnapshot?
    private(set) var weatherProblem: WeatherService.Problem?
    private(set) var locationStatus: LocationService.Status = .notDetermined
    /// While the welcome panel is up, a few flakes fall behind it.
    var isShowingWelcome = false { didSet { refreshScene(pace: .user) } }

    @ObservationIgnored let location = LocationService()
    @ObservationIgnored let weather = WeatherService()
    @ObservationIgnored let environment = EnvironmentMonitor()
    @ObservationIgnored let updater = Updater()
    @ObservationIgnored private(set) var overlay: OverlayController?
    @ObservationIgnored private var director = SceneDirector()
    @ObservationIgnored private var lightning = LightningScheduler(seed: UInt64.random(in: 1...UInt64.max))
    @ObservationIgnored private var resumeTask: Task<Void, Never>?
    @ObservationIgnored private var sceneTimer: Timer?
    @ObservationIgnored private var lastForcedWeather: ForcedWeather?
    @ObservationIgnored private lazy var settingsWindow = SettingsWindowController(model: self)
    @ObservationIgnored private lazy var welcomeWindow = WelcomeWindowController(model: self)
    @ObservationIgnored private lazy var menuBarPointer = MenuBarPointer()

    init(settings: AppSettings) {
        self.settings = settings
        liveSnapshot = StateStore.loadWeather()
        scheduleResume()
    }

    /// Starts everything. Called once the app has finished launching.
    func start() {
        locationStatus = location.status
        let overlay = OverlayController(settings: settings, environment: environment, host: self)
        self.overlay = overlay

        settings.onChange = { [weak self] key in self?.settingsChanged(key) }
        environment.onChange = { [weak self] in self?.overlay?.refreshPolicies() }
        environment.onWake = { [weak self] in
            guard let self else { return }
            self.overlay?.rebuild()
            self.refreshScene(pace: .immediate)
            if Date().timeIntervalSince(self.liveSnapshot?.fetchedAt ?? .distantPast) > 10 * 60 {
                self.weather.refreshNow()
            }
        }
        location.onStatusChange = { [weak self] status in self?.locationStatusChanged(status) }

        weather.locate = { [weak self] in await self?.currentLocation() }
        weather.shouldFetch = { [weak self] in self?.shouldFetchWeather ?? false }
        weather.locationDenied = { [weak self] in self?.locationStatus == .denied }
        weather.onSnapshot = { [weak self] snapshot in
            self?.liveSnapshot = snapshot
            self?.refreshScene(pace: .weather)
        }
        weather.onProblem = { [weak self] problem in self?.weatherProblem = problem }

        environment.setUserPaused(isPaused)
        environment.start()
        overlay.start()
        lastForcedWeather = settings.forcedWeather
        refreshScene(pace: .immediate)
        weather.start()

        // The sun and moon move slowly; re-aim them every minute.
        sceneTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshScene(pace: .weather) }
        }

        if !settings.hasCompletedWelcome {
            showWelcome()
        }
    }

    func willTerminate() {
        overlay?.savePiles()
    }

    private func settingsChanged(_ key: AppSettings.Key) {
        switch key {
        case .layerMode, .intensity, .disabledDisplayIDs:
            // Windows themselves change: levels, particle budgets, which displays exist.
            overlay?.rebuild()
        case .hidesFromScreenCapture, .showsDebugOverlay, .batteryFrameRate, .lowPowerBehavior:
            overlay?.applySettings()
        case .pausedUntil:
            environment.setUserPaused(isPaused)
        case .lastAutomaticCoordinate, .temperatureUnit, .showsTemperature, .hasCompletedWelcome:
            return  // nothing on screen depends on these beyond the menu, which observes them itself
        case .locationMode, .place, .forcedWeather, .disabledEffects:
            break
        }
        if key == .forcedWeather, settings.forcedWeather != lastForcedWeather {
            let backToLive = settings.forcedWeather == nil
            lastForcedWeather = settings.forcedWeather
            // Back to Live: make sure the live weather is current, not whatever was last fetched.
            if backToLive, Date().timeIntervalSince(liveSnapshot?.fetchedAt ?? .distantPast) > 10 * 60 {
                weather.refreshNow()
            }
        }
        refreshScene(pace: .user)
    }

    // MARK: - Location and weather

    private var shouldFetchWeather: Bool {
        let state = environment.global
        return !isPaused && !state.displayAsleep && !state.lowPowerMode
    }

    private func currentLocation() async -> (RoundedCoordinate, String?)? {
        switch settings.locationMode {
        case .manual:
            guard let place = settings.place else { return nil }
            return (place.coordinate, place.name)
        case .automatic:
            if let coordinate = await location.currentCoordinate() {
                settings.lastAutomaticCoordinate = coordinate
                return (coordinate, nil)
            }
            return settings.lastAutomaticCoordinate.map { ($0, nil) }
        }
    }

    /// Switches to automatic location, asking for permission if needed.
    func useAutomaticLocation() {
        settings.locationMode = .automatic
        location.requestPermission()
        weather.refreshNow()
    }

    func choose(place: Place) {
        settings.place = place
        settings.locationMode = .manual
        settings.lastAutomaticCoordinate = nil
        weather.refreshNow()
    }

    func searchCities(_ query: String) async -> [Place] {
        await weather.search(query)
    }

    private func locationStatusChanged(_ status: LocationService.Status) {
        locationStatus = status
        if status == .denied {
            // Permission withdrawn: forget the last automatic location too.
            settings.lastAutomaticCoordinate = nil
            if settings.locationMode == .automatic {
                // Fall back gracefully: city search instead of automatic location.
                settings.locationMode = .manual
            }
        }
        if status == .authorized { weather.refreshNow() }
    }

    // MARK: - The scene

    /// How quickly a scene change blends in.
    enum ScenePace {
        /// The user changed something (a weather, Live, an effect): respond within seconds.
        case user
        /// The weather itself changed: drift over 45 seconds, as weather does.
        case weather
        /// At launch: show the restored scene straight away.
        case immediate
    }

    /// Recomputes the scene the displays should blend toward.
    func refreshScene(pace: ScenePace) {
        let now = Date()
        let effects = settings.effectToggles
        let coordinate = liveSnapshot?.coordinate ?? settings.place?.coordinate ?? settings.lastAutomaticCoordinate
        let target: SceneConfig
        if let forced = settings.forcedWeather {
            target = SceneDirector.config(for: forced, effects: effects, date: now, coordinate: coordinate)
        } else if isShowingWelcome && liveSnapshot == nil {
            var preview = SceneDirector.config(for: .snow, effects: effects, date: now, coordinate: coordinate)
            preview.snow = 0.3
            preview.accumulates = false
            target = preview
        } else if let liveSnapshot {
            target = SceneDirector.config(for: liveSnapshot, effects: effects, date: now)
        } else {
            target = .calm
        }
        let duration: TimeInterval =
            switch pace {
            case .user: SceneDirector.forcedTransition
            case .weather: SceneDirector.liveTransition
            case .immediate: 0
            }
        let changed = director.setTarget(target, at: now, duration: duration)
        // Idle displays only need waking when there's something new to show.
        if changed || pace != .weather { overlay?.wakeAll() }
    }

    // MARK: - Menu bar

    var forcedWeather: ForcedWeather? { settings.forcedWeather }
    var liveCondition: WeatherCondition? { liveSnapshot?.condition }
    var condition: WeatherCondition? { forcedWeather?.condition ?? liveCondition }
    var isDay: Bool { forcedWeather?.isDay ?? liveSnapshot?.isDay ?? true }
    /// Only ever a real reading. Forced weather has no temperature of its own.
    var temperatureCelsius: Double? { liveSnapshot?.temperatureCelsius }
    var locationName: String? {
        switch settings.locationMode {
        case .manual: settings.place?.name
        case .automatic: liveSnapshot?.locationName
        }
    }

    var symbolName: String {
        condition?.symbolName(isDay: isDay) ?? WeatherCondition.placeholderSymbolName
    }

    /// The menu bar mirrors what's on screen: a forced weather shows its symbol alone, because the
    /// real temperature outside wouldn't match the weather being shown.
    var temperatureText: String? {
        guard forcedWeather == nil, settings.showsTemperatureInMenuBar, let temperatureCelsius else { return nil }
        return TemperatureFormatter.string(celsius: temperatureCelsius, unit: settings.temperatureUnit)
    }

    /// First line of the menu, e.g. "Snow · Oslo" or "Heavy snow · chosen by you".
    var statusLine: String {
        if let forcedWeather {
            return "\(forcedWeather.displayName) · chosen by you"
        }
        if !settings.hasLocation { return "Choose a location to begin" }
        guard let liveSnapshot else {
            switch weatherProblem {
            case .unreachable: return "Can’t reach the weather service"
            case .locationDenied: return "Location is off: choose a city"
            default: return "Waiting for weather…"
            }
        }
        var line = "Live: " + liveSnapshot.condition.displayName
        if let locationName { line += " · \(locationName)" }
        if weatherProblem == .unreachable { line += " (offline)" }
        return line
    }

    // MARK: - Windows

    func showSettings() {
        settingsWindow.show()
    }

    func showWelcome() {
        isShowingWelcome = true
        welcomeWindow.show()
    }

    func finishWelcome() {
        // The panel's snow spills onto the desktop when it's snowing (or while it's still showing
        // its placeholder snow).
        let snowy = condition.map { [WeatherCondition.snow, .heavySnow, .freezingRain].contains($0) } ?? true
        welcomeWindow.dismiss(spillingSnow: snowy && settings.isEffectEnabled(.snow))
    }

    func welcomeDidClose() {
        let firstTime = !settings.hasCompletedWelcome
        if firstTime { settings.hasCompletedWelcome = true }
        if isShowingWelcome { isShowingWelcome = false }
        if firstTime {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(0.6))
                self?.menuBarPointer.show()
            }
        }
    }

    func clearSettledSnow() {
        overlay?.clearSettledSnow()
    }

    /// Plain text for bug reports. No location, coordinates or city name.
    var diagnostics: String {
        let info = Bundle.main.infoDictionary
        let version =
            "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
        #if DIRECT
            let flavour = "Direct"
        #else
            let flavour = "App Store"
        #endif
        let state = environment.global
        return """
            Windowsill \(version), \(flavour) build
            macOS \(ProcessInfo.processInfo.operatingSystemVersionString)
            condition: \(debugCondition)
            weather problem: \(weatherProblem.map { "\($0)" } ?? "none")
            battery: \(state.onBattery), low power: \(state.lowPowerMode), thermal: \(state.thermal), \
            reduce motion: \(state.reduceMotion), locked: \(state.screenLocked)
            \(settings.diagnosticsSummary)
            \(overlay?.diagnostics ?? "no displays")
            """
    }

    // MARK: - Pausing

    var isPaused: Bool { PauseSchedule.isPaused(until: settings.pausedUntil, now: .now) }

    func pauseForOneHour() { pause(until: PauseSchedule.oneHour(from: .now)) }
    func pauseUntilTomorrow() { pause(until: PauseSchedule.tomorrow(from: .now)) }

    func resume() {
        resumeTask?.cancel()
        settings.pausedUntil = nil
        weather.refreshNow()
    }

    private func pause(until date: Date) {
        settings.pausedUntil = date
        scheduleResume()
    }

    /// Clears the pause when it ends, so observers see the change without polling.
    private func scheduleResume() {
        resumeTask?.cancel()
        guard let until = settings.pausedUntil else { return }
        guard until > .now else {
            settings.pausedUntil = nil
            return
        }
        resumeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(until.timeIntervalSinceNow))
            guard !Task.isCancelled else { return }
            self?.settings.pausedUntil = nil
        }
    }
}

extension AppModel: SceneHost {
    func sceneConfig(at date: Date) -> SceneConfig {
        director.current(at: date)
    }

    func flashBrightness(at time: Double, storm: Float) -> Float {
        lightning.brightness(
            at: time, storm: storm, enabled: settings.isEffectEnabled(.lightning),
            reduceMotion: environment.global.reduceMotion)
    }

    var particleOpacity: Float {
        switch settings.intensity {
        case .subtle: 0.8
        case .medium: 0.9
        case .full: 1
        }
    }

    var lightIntensity: Float {
        switch settings.intensity {
        case .subtle: 0.75
        case .medium: 1
        case .full: 1.6
        }
    }

    func isSceneChanging(at date: Date) -> Bool {
        !director.transition.isFinished(at: date)
    }

    var debugCondition: String {
        if let forcedWeather { return "\(forcedWeather.displayName) (chosen)" }
        guard let liveSnapshot else { return "no weather yet" }
        let age = Int(Date().timeIntervalSince(liveSnapshot.fetchedAt) / 60)
        return
            "\(liveSnapshot.condition.displayName), WMO \(liveSnapshot.wmoCode), \(Int(liveSnapshot.windSpeedKilometresPerHour)) km/h, \(age) min old"
    }
}
