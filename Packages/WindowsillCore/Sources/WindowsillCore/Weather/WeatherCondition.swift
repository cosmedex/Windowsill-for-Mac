import Foundation

/// The weather conditions Windowsill distinguishes. WMO code mapping arrives in M5.
public enum WeatherCondition: String, CaseIterable, Codable, Sendable {
    case clear
    case partlyCloudy
    case overcast
    case fog
    case drizzle
    case rain
    case heavyRain
    case freezingRain
    case snow
    case heavySnow
    case thunderstorm

    /// Short, sentence-case name for menus.
    public var displayName: String {
        switch self {
        case .clear: "Clear"
        case .partlyCloudy: "Partly cloudy"
        case .overcast: "Overcast"
        case .fog: "Fog"
        case .drizzle: "Drizzle"
        case .rain: "Rain"
        case .heavyRain: "Heavy rain"
        case .freezingRain: "Freezing rain"
        case .snow: "Snow"
        case .heavySnow: "Heavy snow"
        case .thunderstorm: "Thunderstorm"
        }
    }

    /// SF Symbol for the menu bar. Night variants are picked when `isDay` is false.
    public func symbolName(isDay: Bool = true) -> String {
        switch self {
        case .clear: isDay ? "sun.max" : "moon.stars"
        case .partlyCloudy: isDay ? "cloud.sun" : "cloud.moon"
        case .overcast: "cloud"
        case .fog: "cloud.fog"
        case .drizzle: "cloud.drizzle"
        case .rain: "cloud.rain"
        case .heavyRain: "cloud.heavyrain"
        case .freezingRain: "cloud.sleet"
        case .snow: "cloud.snow"
        case .heavySnow: "snowflake"
        case .thunderstorm: "cloud.bolt.rain"
        }
    }

    /// Symbol shown before any weather has loaded.
    public static let placeholderSymbolName = "cloud"
}
