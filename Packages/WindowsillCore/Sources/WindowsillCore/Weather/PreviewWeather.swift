import Foundation

/// Forced weather for testing and demos ("Preview Weather" in the menu).
public enum PreviewWeather: String, CaseIterable, Codable, Sendable, Identifiable {
    case snow
    case heavySnow
    case rain
    case drizzle
    case storm
    case sun
    case fog
    case clear

    public var id: String { rawValue }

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

    /// "Sun" previews a bright day; "Clear" previews a clear night, so both palettes can be checked.
    public var isDay: Bool { self != .clear }

    /// A plausible temperature so the menu bar looks real during demos.
    public var temperatureCelsius: Double {
        switch self {
        case .snow: -2
        case .heavySnow: -6
        case .rain: 9
        case .drizzle: 11
        case .storm: 19
        case .sun: 24
        case .fog: 6
        case .clear: 12
        }
    }
}
