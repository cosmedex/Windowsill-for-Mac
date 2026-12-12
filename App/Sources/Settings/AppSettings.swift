import Foundation
import Observation
import WindowsillCore

/// User preferences, persisted to UserDefaults. Every property writes through on change.
@MainActor
@Observable
final class AppSettings {
    @ObservationIgnored private let defaults: UserDefaults

    var locationMode: LocationMode { didSet { store(locationMode.rawValue, .locationMode) } }
    var manualCityName: String { didSet { store(manualCityName, .manualCityName) } }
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
    var pausedUntil: Date? { didSet { store(pausedUntil, .pausedUntil) } }
    /// Weather picked from the menu's Weather submenu; nil means Live. Persists until changed.
    var forcedWeather: ForcedWeather? { didSet { store(forcedWeather?.rawValue, .forcedWeather) } }

    /// The unit to display right now, resolving "Same as System Settings".
    var temperatureUnit: TemperatureUnit {
        temperatureUnitPreference.resolved(systemUnit: Self.systemTemperatureUnit)
    }

    /// Follows System Settings › Language & Region › Temperature.
    static var systemTemperatureUnit: TemperatureUnit {
        UnitTemperature(forLocale: .autoupdatingCurrent, usage: .weather) == .fahrenheit ? .fahrenheit : .celsius
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func value<T: RawRepresentable>(_ key: Key, default fallback: T) -> T {
            guard let raw = defaults.object(forKey: key.rawValue) as? T.RawValue else { return fallback }
            return T(rawValue: raw) ?? fallback
        }
        locationMode = value(.locationMode, default: .manual)
        manualCityName = defaults.string(forKey: Key.manualCityName.rawValue) ?? ""
        // Values stored before "system" existed ("celsius", "fahrenheit") still decode.
        temperatureUnitPreference = value(.temperatureUnit, default: .system)
        showsTemperatureInMenuBar = defaults.object(forKey: Key.showsTemperature.rawValue) as? Bool ?? true
        intensity = value(.intensity, default: .subtle)
        layerMode = value(.layerMode, default: .desktop)
        disabledEffects = Set(
            (defaults.stringArray(forKey: Key.disabledEffects.rawValue) ?? []).compactMap { EffectKind(rawValue: $0) })
        batteryFrameRate = value(.batteryFrameRate, default: .fps30)
        lowPowerBehavior = value(.lowPowerBehavior, default: .pause)
        disabledDisplayIDs = Set(defaults.stringArray(forKey: Key.disabledDisplayIDs.rawValue) ?? [])
        showsDebugOverlay = defaults.bool(forKey: Key.showsDebugOverlay.rawValue)
        pausedUntil = defaults.object(forKey: Key.pausedUntil.rawValue) as? Date
        forcedWeather = defaults.string(forKey: Key.forcedWeather.rawValue).flatMap { ForcedWeather(rawValue: $0) }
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

    // MARK: - Persistence

    private enum Key: String {
        case locationMode = "location.mode"
        case manualCityName = "location.manualCityName"
        case temperatureUnit = "units.temperature"
        case showsTemperature = "menuBar.showsTemperature"
        case intensity = "scene.intensity"
        case layerMode = "scene.layerMode"
        case disabledEffects = "scene.disabledEffects"
        case batteryFrameRate = "power.batteryFrameRate"
        case lowPowerBehavior = "power.lowPowerBehavior"
        case disabledDisplayIDs = "displays.disabled"
        case showsDebugOverlay = "debug.showsOverlay"
        case pausedUntil = "pause.until"
        case forcedWeather = "scene.forcedWeather"
    }

    private func store(_ value: Any?, _ key: Key) {
        if let value {
            defaults.set(value, forKey: key.rawValue)
        } else {
            defaults.removeObject(forKey: key.rawValue)
        }
    }
}
