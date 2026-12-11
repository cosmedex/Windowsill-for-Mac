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

public enum TemperatureUnit: String, CaseIterable, Codable, Sendable, Identifiable {
    case celsius
    case fahrenheit

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .celsius: "Celsius (°C)"
        case .fahrenheit: "Fahrenheit (°F)"
        }
    }

    /// Fahrenheit for the US and a few others, Celsius everywhere else.
    public static func defaultUnit(regionCode: String?) -> TemperatureUnit {
        let fahrenheitRegions: Set<String> = ["US", "LR", "MM", "BS", "BZ", "KY", "PW", "FM", "MH"]
        guard let regionCode else { return .celsius }
        return fahrenheitRegions.contains(regionCode.uppercased()) ? .fahrenheit : .celsius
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

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .snow: "Snow"
        case .rain: "Rain"
        case .accumulation: "Snow piling behind the Dock"
        case .sun: "Sunlight"
        case .fog: "Fog"
        case .lightning: "Lightning flashes"
        }
    }

    /// Effects that ship in v1. The rest show in Settings as "coming later".
    public var isAvailable: Bool {
        switch self {
        case .snow, .rain, .accumulation: true
        case .sun, .fog, .lightning: false
        }
    }
}
