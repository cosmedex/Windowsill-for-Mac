import Foundation

/// How much weather to show. Particle budgets per tier are fixed in advance (see CLAUDE.md).
public enum Intensity: String, CaseIterable, Codable, Sendable, Identifiable {
    case subtle
    case medium
    case full

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .subtle: "Subtle"
        case .medium: "Medium"
        case .full: "Full"
        }
    }
}

/// Where the weather window sits in the window stack.
public enum LayerMode: String, CaseIterable, Codable, Sendable, Identifiable {
    /// Just above the wallpaper, behind every app window. The default.
    case desktop
    /// Above app windows, below the Dock. Opt in.
    case overlay

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .desktop: "Desktop"
        case .overlay: "Overlay"
        }
    }
}

/// A concrete unit to display temperatures in.
public enum TemperatureUnit: String, CaseIterable, Codable, Sendable {
    case celsius
    case fahrenheit
}

/// What the user picked in Settings. `system` follows System Settings › Language & Region › Temperature.
public enum TemperatureUnitPreference: String, CaseIterable, Codable, Sendable, Identifiable {
    case system
    case celsius
    case fahrenheit

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .system: "Same as System Settings"
        case .celsius: "Celsius (°C)"
        case .fahrenheit: "Fahrenheit (°F)"
        }
    }

    /// The unit to display, given what macOS is set to.
    public func resolved(systemUnit: TemperatureUnit) -> TemperatureUnit {
        switch self {
        case .system: systemUnit
        case .celsius: .celsius
        case .fahrenheit: .fahrenheit
        }
    }
}

public enum LocationMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case automatic
    case manual

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .automatic: "Automatic"
        case .manual: "Choose a city"
        }
    }
}

/// What to do in Low Power Mode or a serious thermal state.
public enum LowPowerBehavior: String, CaseIterable, Codable, Sendable, Identifiable {
    case pause
    case still

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .pause: "Pause"
        case .still: "Show a still scene"
        }
    }
}

/// Frame-rate cap while on battery.
public enum BatteryFrameRate: Int, CaseIterable, Codable, Sendable, Identifiable {
    case fps30 = 30
    case fps60 = 60

    public var id: Int { rawValue }
    public var displayName: String { "\(rawValue) fps" }
}

/// Weather effects the user can switch off individually.
public enum EffectKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case snow
    case rain
    case accumulation
    case sun
    case fog
    case lightning
    case raindrops
    case frost

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .snow: "Snow"
        case .rain: "Rain"
        case .accumulation: "Snow piling behind the Dock"
        case .sun: "Sunlight"
        case .fog: "Fog"
        case .lightning: "Lightning flashes"
        case .raindrops: "Raindrops on the glass"
        case .frost: "Frost on freezing days"
        }
    }

    /// Every effect has shipped. Kept so a future effect can be hidden until it's ready.
    public var isAvailable: Bool { true }
}
