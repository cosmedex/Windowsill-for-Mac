import Foundation
import Observation
import WindowsillCore

/// User preferences, persisted to UserDefaults. Every property writes through on change and
/// notifies `onChange`, which the app uses to update the scene, windows and polling.
@MainActor
@Observable
final class AppSettings {
    @ObservationIgnored private let defaults: UserDefaults
    /// Called after a setting actually changes, with which one.
    @ObservationIgnored var onChange: (@MainActor (Key) -> Void)?

    var locationMode: LocationMode { didSet { store(locationMode.rawValue, .locationMode) } }
    /// The city chosen in search (manual location).
    var place: Place? { didSet { storeCodable(place, .place) } }
    /// The last automatic location, rounded. Kept so the scene restores offline and the sun
    /// and moon have a latitude before the first fix.
    var lastAutomaticCoordinate: RoundedCoordinate? {
        didSet { storeCodable(lastAutomaticCoordinate, .lastAutomaticCoordinate) }
    }
    var temperatureUnitPreference: TemperatureUnitPreference {
        didSet { store(temperatureUnitPreference.rawValue, .temperatureUnit) }
    }
    var showsTemperatureInMenuBar: Bool { didSet { store(showsTemperatureInMenuBar, .showsTemperature) } }
    var intensity: Intensity { didSet { store(intensity.rawValue, .intensity) } }
    var layerMode: LayerMode { didSet { store(layerMode.rawValue, .layerMode) } }
    var disabledEffects: Set<EffectKind> {
        didSet { store(disabledEffects.map(\.rawValue).sorted(), .disabledEffects) }
    }
    var batteryFrameRate: BatteryFrameRate { didSet { store(batteryFrameRate.rawValue, .batteryFrameRate) } }
    var lowPowerBehavior: LowPowerBehavior { didSet { store(lowPowerBehavior.rawValue, .lowPowerBehavior) } }
    /// Stable display UUIDs (see `DisplayIdentity`) the user switched off.
    var disabledDisplayIDs: Set<String> {
        didSet { store(disabledDisplayIDs.sorted(), .disabledDisplayIDs) }
    }
    var showsDebugOverlay: Bool { didSet { store(showsDebugOverlay, .showsDebugOverlay) } }
    /// Keep the weather out of screenshots, recordings and screen sharing.
    var hidesFromScreenCapture: Bool { didSet { store(hidesFromScreenCapture, .hidesFromScreenCapture) } }
    var pausedUntil: Date? { didSet { store(pausedUntil, .pausedUntil) } }
    /// Weather picked from the menu's Weather submenu; nil means Live. Persists until changed.
    var forcedWeather: ForcedWeather? { didSet { store(forcedWeather?.rawValue, .forcedWeather) } }
    var hasCompletedWelcome: Bool { didSet { store(hasCompletedWelcome, .hasCompletedWelcome) } }

    /// The unit to display right now, resolving "Same as System Settings".
    var temperatureUnit: TemperatureUnit {
        temperatureUnitPreference.resolved(systemUnit: Self.systemTemperatureUnit)
    }

    /// Follows System Settings › Language & Region › Temperature.
    static var systemTemperatureUnit: TemperatureUnit {
        UnitTemperature(forLocale: .autoupdatingCurrent, usage: .weather) == .fahrenheit ? .fahrenheit : .celsius
    }

    var effectToggles: EffectToggles {
        EffectToggles(
            snow: isEffectEnabled(.snow), rain: isEffectEnabled(.rain), accumulation: isEffectEnabled(.accumulation),
            sun: isEffectEnabled(.sun), fog: isEffectEnabled(.fog), lightning: isEffectEnabled(.lightning),
            raindrops: isEffectEnabled(.raindrops), frost: isEffectEnabled(.frost))
    }

    /// Whether a location has been chosen at all.
    var hasLocation: Bool {
        switch locationMode {
        case .manual: place != nil
        case .automatic: true
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func value<T: RawRepresentable>(_ key: Key, default fallback: T) -> T {
            guard let raw = defaults.object(forKey: key.rawValue) as? T.RawValue else { return fallback }
            return T(rawValue: raw) ?? fallback
        }
        func decoded<T: Decodable>(_ key: Key) -> T? {
            guard let data = defaults.data(forKey: key.rawValue) else { return nil }
            return try? JSONDecoder().decode(T.self, from: data)
        }
        locationMode = value(.locationMode, default: .manual)
        place = decoded(.place)
        lastAutomaticCoordinate = decoded(.lastAutomaticCoordinate)
        // Values stored before "system" existed ("celsius", "fahrenheit") still decode.
        temperatureUnitPreference = value(.temperatureUnit, default: .system)
        // bool(forKey:) also reads launch arguments like `-menuBar.showsTemperature NO`.
        func flag(_ key: Key, default fallback: Bool) -> Bool {
            defaults.object(forKey: key.rawValue) == nil ? fallback : defaults.bool(forKey: key.rawValue)
        }
        showsTemperatureInMenuBar = flag(.showsTemperature, default: true)
        intensity = value(.intensity, default: .subtle)
        layerMode = value(.layerMode, default: .desktop)
        disabledEffects = Set(
            (defaults.stringArray(forKey: Key.disabledEffects.rawValue) ?? []).compactMap { EffectKind(rawValue: $0) })
        batteryFrameRate = value(.batteryFrameRate, default: .fps30)
        lowPowerBehavior = value(.lowPowerBehavior, default: .pause)
        disabledDisplayIDs = Set(defaults.stringArray(forKey: Key.disabledDisplayIDs.rawValue) ?? [])
        showsDebugOverlay = defaults.bool(forKey: Key.showsDebugOverlay.rawValue)
        hidesFromScreenCapture = flag(.hidesFromScreenCapture, default: true)
        pausedUntil = defaults.object(forKey: Key.pausedUntil.rawValue) as? Date
        forcedWeather = defaults.string(forKey: Key.forcedWeather.rawValue).flatMap { ForcedWeather(rawValue: $0) }
        hasCompletedWelcome = defaults.bool(forKey: Key.hasCompletedWelcome.rawValue)
    }

    func isEffectEnabled(_ effect: EffectKind) -> Bool {
        effect.isAvailable && !disabledEffects.contains(effect)
    }

    func setEffect(_ effect: EffectKind, enabled: Bool) {
        if enabled {
            disabledEffects.remove(effect)
        } else {
            disabledEffects.insert(effect)
        }
    }

    func isDisplayEnabled(_ displayID: String) -> Bool {
        !disabledDisplayIDs.contains(displayID)
    }

    func setDisplay(_ displayID: String, enabled: Bool) {
        if enabled {
            disabledDisplayIDs.remove(displayID)
        } else {
            disabledDisplayIDs.insert(displayID)
        }
    }

    /// A plain description for Copy Diagnostics. Contains no location.
    var diagnosticsSummary: String {
        [
            "intensity: \(intensity.rawValue)", "layer: \(layerMode.rawValue)",
            "location mode: \(locationMode.rawValue)", "forced weather: \(forcedWeather?.rawValue ?? "live")",
            "disabled effects: \(disabledEffects.map(\.rawValue).sorted())",
            "battery fps: \(batteryFrameRate.rawValue)", "low power: \(lowPowerBehavior.rawValue)",
            "hidden from capture: \(hidesFromScreenCapture)", "disabled displays: \(disabledDisplayIDs.count)",
        ].joined(separator: "\n")
    }

    // MARK: - Persistence

    enum Key: String {
        case locationMode = "location.mode"
        case place = "location.place"
        case lastAutomaticCoordinate = "location.lastAutomatic"
        case temperatureUnit = "units.temperature"
        case showsTemperature = "menuBar.showsTemperature"
        case intensity = "scene.intensity"
        case layerMode = "scene.layerMode"
        case disabledEffects = "scene.disabledEffects"
        case batteryFrameRate = "power.batteryFrameRate"
        case lowPowerBehavior = "power.lowPowerBehavior"
        case disabledDisplayIDs = "displays.disabled"
        case showsDebugOverlay = "debug.showsOverlay"
        case hidesFromScreenCapture = "privacy.hidesFromScreenCapture"
        case pausedUntil = "pause.until"
        case forcedWeather = "scene.forcedWeather"
        case hasCompletedWelcome = "onboarding.completed"
    }

    private func store(_ value: Any?, _ key: Key) {
        let old = defaults.object(forKey: key.rawValue)
        if let value {
            // Writing the same value again changes nothing: don't wake the rest of the app for it.
            if let old, (old as AnyObject).isEqual(value) { return }
            defaults.set(value, forKey: key.rawValue)
        } else {
            if old == nil { return }
            defaults.removeObject(forKey: key.rawValue)
        }
        onChange?(key)
    }

    private func storeCodable<T: Encodable>(_ value: T?, _ key: Key) {
        store(value.flatMap { try? JSONEncoder().encode($0) }, key)
    }
}
