import Foundation

/// The sun's position, computed locally from the date and (rounded) coordinate. NOAA's
/// low-precision algorithm: good to a fraction of a degree, which is far more than a glow needs.
public enum SolarPosition {
    public struct Position: Equatable, Sendable {
        /// Degrees above the horizon (negative below).
        public var elevation: Double
        /// Degrees clockwise from north.
        public var azimuth: Double
        /// Local solar time in hours (12 = solar noon).
        public var solarHour: Double
    }

    public static func position(at date: Date, latitude: Double, longitude: Double) -> Position {
        let julianDay = date.timeIntervalSince1970 / 86_400 + 2_440_587.5
        let century = (julianDay - 2_451_545) / 36_525

        let meanLongitude = (280.46646 + century * (36_000.76983 + century * 0.0003032))
            .truncatingRemainder(dividingBy: 360)
        let meanAnomaly = 357.52911 + century * (35_999.05029 - 0.0001537 * century)
        let eccentricity = 0.016708634 - century * (0.000042037 + 0.0000001267 * century)
        let m = radians(meanAnomaly)
        let centre =
            sin(m) * (1.914602 - century * (0.004817 + 0.000014 * century))
            + sin(2 * m) * (0.019993 - 0.000101 * century) + sin(3 * m) * 0.000289
        let trueLongitude = meanLongitude + centre
        let omega = 125.04 - 1934.136 * century
        let apparentLongitude = trueLongitude - 0.00569 - 0.00478 * sin(radians(omega))
        let obliquity =
            23 + (26 + (21.448 - century * (46.815 + century * (0.00059 - century * 0.001813))) / 60) / 60
        let correctedObliquity = obliquity + 0.00256 * cos(radians(omega))
        let declination = asin(sin(radians(correctedObliquity)) * sin(radians(apparentLongitude)))

        let y = pow(tan(radians(correctedObliquity) / 2), 2)
        let l0 = radians(meanLongitude)
        let equationOfTime =
            4
            * degrees(
                y * sin(2 * l0) - 2 * eccentricity * sin(m) + 4 * eccentricity * y * sin(m) * cos(2 * l0)
                    - 0.5 * y * y * sin(4 * l0) - 1.25 * eccentricity * eccentricity * sin(2 * m))

        let utcMinutes = date.timeIntervalSince1970.truncatingRemainder(dividingBy: 86_400) / 60
        var trueSolarMinutes = (utcMinutes + equationOfTime + 4 * longitude).truncatingRemainder(dividingBy: 1440)
        if trueSolarMinutes < 0 { trueSolarMinutes += 1440 }
        let hourAngle = radians(trueSolarMinutes / 4 - 180)

        let lat = radians(latitude)
        let cosZenith = sin(lat) * sin(declination) + cos(lat) * cos(declination) * cos(hourAngle)
        let zenith = acos(min(max(cosZenith, -1), 1))
        let elevation = 90 - degrees(zenith)

        var azimuth =
            degrees(
                atan2(sin(hourAngle), cos(hourAngle) * sin(lat) - tan(declination) * cos(lat))) + 180
        azimuth = azimuth.truncatingRemainder(dividingBy: 360)

        return Position(elevation: elevation, azimuth: azimuth, solarHour: trueSolarMinutes / 60)
    }

    /// The sun's day around `date`: sunrise, sunset and how high it gets at solar noon.
    public struct DaylightSpan: Equatable, Sendable {
        public var sunrise: Date
        public var sunset: Date
        public var noonElevation: Double

        /// 0 at sunrise, 0.5 at solar noon, 1 at sunset; nil outside daylight.
        public func progress(at date: Date) -> Double? {
            guard date >= sunrise, date <= sunset, sunset > sunrise else { return nil }
            return date.timeIntervalSince(sunrise) / sunset.timeIntervalSince(sunrise)
        }
    }

    /// The horizon the sunrise and sunset times use (refraction and the sun's radius).
    static let horizon = -0.833

    /// Sunrise and sunset for the solar day containing `date`, found by stepping out from solar
    /// noon and bisecting the horizon crossings. Nil in polar night; polar day spans 24 hours.
    public static func daylightSpan(containing date: Date, latitude: Double, longitude: Double) -> DaylightSpan? {
        let here = position(at: date, latitude: latitude, longitude: longitude)
        let noon = date.addingTimeInterval((12 - here.solarHour) * 3600)
        let noonElevation = position(at: noon, latitude: latitude, longitude: longitude).elevation
        guard noonElevation > horizon else { return nil }

        func elevation(_ d: Date) -> Double { position(at: d, latitude: latitude, longitude: longitude).elevation }
        func crossing(direction: Double) -> Date {
            var inside = noon
            for step in 1...80 {  // 10-minute steps, up to ~13 hours
                let candidate = noon.addingTimeInterval(direction * Double(step) * 600)
                if elevation(candidate) <= horizon {
                    var low = inside
                    var high = candidate
                    for _ in 0..<12 {
                        let middle = Date(
                            timeIntervalSince1970: (low.timeIntervalSince1970 + high.timeIntervalSince1970) / 2)
                        if elevation(middle) > horizon { low = middle } else { high = middle }
                    }
                    return low
                }
                inside = candidate
            }
            return noon.addingTimeInterval(direction * 12 * 3600)
        }
        return DaylightSpan(
            sunrise: crossing(direction: -1), sunset: crossing(direction: 1), noonElevation: noonElevation)
    }

    static func radians(_ degrees: Double) -> Double { degrees * .pi / 180 }
    static func degrees(_ radians: Double) -> Double { radians * 180 / .pi }
}

public enum MoonPhase {
    /// A known new moon: 2000-01-06 18:14 UTC.
    static let referenceNewMoon = Date(timeIntervalSince1970: 947_182_440)
    public static let synodicMonthDays = 29.530588853

    /// 0 = new moon, 0.25 = first quarter, 0.5 = full, 0.75 = last quarter.
    public static func phase(at date: Date) -> Double {
        let days = date.timeIntervalSince(referenceNewMoon) / 86_400
        var fraction = (days / synodicMonthDays).truncatingRemainder(dividingBy: 1)
        if fraction < 0 { fraction += 1 }
        return fraction
    }

    /// How much of the disc is lit, 0…1.
    public static func illumination(phase: Double) -> Double {
        (1 - cos(2 * .pi * phase)) / 2
    }
}
