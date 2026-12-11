import Foundation

public enum TemperatureFormatter {
    /// Whole degrees with a true minus sign (U+2212), e.g. "−3°". Never shows "−0°".
    public static func string(celsius: Double, unit: TemperatureUnit) -> String {
        let value = unit == .celsius ? celsius : celsius * 9 / 5 + 32
        let rounded = Int(value.rounded())
        if rounded < 0 {
            return "\u{2212}\(-rounded)°"
        }
        return "\(rounded)°"
    }
}
