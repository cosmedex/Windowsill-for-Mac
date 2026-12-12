import Foundation

/// Weather the user picks from the menu's Weather submenu, overriding live weather until they
/// choose Live again. It's a real feature (for mood, demos and testing), so the choice is persisted.
public enum ForcedWeather: String, CaseIterable, Codable, Sendable, Identifiable {
    case snow
    case heavySnow
    case rain
    case drizzle
    case storm
    case sun
    case fog
    case clear

    public var id: String { rawValue }

    /// Sentence case, for the menu's status line ("Heavy snow · chosen by you").
    public var displayName: String {
        switch self {
        case .snow: "Snow"
        case .heavySnow: "Heavy snow"
        case .rain: "Rain"
        case .drizzle: "Drizzle"
        case .storm: "Storm"
        case .sun: "Sun"
        case .fog: "Fog"
        case .clear: "Clear night"
        }
    }

    /// Title case, for menu items (macOS HIG).
    public var menuTitle: String {
        switch self {
        case .snow: "Snow"
        case .heavySnow: "Heavy Snow"
        case .rain: "Rain"
        case .drizzle: "Drizzle"
        case .storm: "Storm"
        case .sun: "Sun"
        case .fog: "Fog"
        case .clear: "Clear Night"
        }
    }

    public var condition: WeatherCondition {
        switch self {
        case .snow: .snow
        case .heavySnow: .heavySnow
        case .rain: .rain
        case .drizzle: .drizzle
        case .storm: .thunderstorm
        case .sun, .clear: .clear
        case .fog: .fog
        }
    }

    /// "Sun" is a bright day; "Clear night" is a clear night, so both palettes can be seen.
    public var isDay: Bool { self != .clear }
}
