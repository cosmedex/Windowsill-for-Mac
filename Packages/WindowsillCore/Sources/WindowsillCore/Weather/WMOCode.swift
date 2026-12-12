import Foundation

/// Maps WMO weather interpretation codes (as Open-Meteo reports them) to Windowsill's conditions.
/// https://open-meteo.com/en/docs (WMO Weather interpretation codes)
public enum WMOCode {
    /// Rain heavier than this (mm per hour) counts as heavy rain whatever the code says.
    public static let heavyRainMillimetresPerHour = 7.6
    /// Snow heavier than this (cm per hour) counts as heavy snow.
    public static let heavySnowCentimetresPerHour = 2.5

    public static func condition(code: Int) -> WeatherCondition {
        switch code {
        case 0, 1: .clear
        case 2: .partlyCloudy
        case 3: .overcast
        case 45, 48: .fog
        case 51, 53, 55: .drizzle
        case 56, 57, 66, 67: .freezingRain
        case 61, 63, 80, 81: .rain
        case 65, 82: .heavyRain
        case 71, 73, 77, 85: .snow
        case 75, 86: .heavySnow
        case 95, 96, 99: .thunderstorm
        default: .overcast
        }
    }

    /// The condition, upgraded to "heavy" when the measured amounts say so. `hours` is the length
    /// of the interval the amounts cover (Open-Meteo's current values cover 15 minutes).
    public static func condition(code: Int, rainMillimetres: Double, snowfallCentimetres: Double, hours: Double)
        -> WeatherCondition
    {
        let base = condition(code: code)
        let interval = max(hours, 0.25)
        switch base {
        case .rain where rainMillimetres / interval >= heavyRainMillimetresPerHour:
            return .heavyRain
        case .snow where snowfallCentimetres / interval >= heavySnowCentimetresPerHour:
            return .heavySnow
        default:
            return base
        }
    }
}
