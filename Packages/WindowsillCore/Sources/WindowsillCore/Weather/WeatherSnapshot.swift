import Foundation

/// Current conditions at one place and time, already validated and clamped to sane ranges.
public struct WeatherSnapshot: Codable, Equatable, Sendable {
    public var condition: WeatherCondition
    public var wmoCode: Int
    public var temperatureCelsius: Double
    /// Precipitation over the model's current interval, in millimetres.
    public var precipitationMillimetres: Double
    public var rainMillimetres: Double
    /// Snowfall in centimetres.
    public var snowfallCentimetres: Double
    /// Cloud cover, 0–100 %.
    public var cloudCover: Double
    public var windSpeedKilometresPerHour: Double
    /// Meteorological direction the wind blows *from*, in degrees (0 = north, 90 = east).
    public var windDirectionDegrees: Double
    public var isDay: Bool
    public var visibilityMetres: Double
    public var sunrise: Date?
    public var sunset: Date?
    public var fetchedAt: Date
    public var coordinate: RoundedCoordinate
    public var locationName: String?

    public init(
        condition: WeatherCondition, wmoCode: Int, temperatureCelsius: Double, precipitationMillimetres: Double,
        rainMillimetres: Double, snowfallCentimetres: Double, cloudCover: Double, windSpeedKilometresPerHour: Double,
        windDirectionDegrees: Double, isDay: Bool, visibilityMetres: Double, sunrise: Date?, sunset: Date?,
        fetchedAt: Date, coordinate: RoundedCoordinate, locationName: String?
    ) {
        self.condition = condition
        self.wmoCode = wmoCode
        self.temperatureCelsius = temperatureCelsius
        self.precipitationMillimetres = precipitationMillimetres
        self.rainMillimetres = rainMillimetres
        self.snowfallCentimetres = snowfallCentimetres
        self.cloudCover = cloudCover
        self.windSpeedKilometresPerHour = windSpeedKilometresPerHour
        self.windDirectionDegrees = windDirectionDegrees
        self.isDay = isDay
        self.visibilityMetres = visibilityMetres
        self.sunrise = sunrise
        self.sunset = sunset
        self.fetchedAt = fetchedAt
        self.coordinate = coordinate
        self.locationName = locationName
    }
}

/// A coordinate rounded to 2 decimal places (about 1.1 km). The only kind of coordinate that may
/// leave the Mac: every network request takes one of these, never a raw location.
public struct RoundedCoordinate: Codable, Equatable, Hashable, Sendable {
    public let latitude: Double
    public let longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = Self.round(min(max(latitude, -90), 90))
        self.longitude = Self.round(min(max(longitude, -180), 180))
    }

    /// Decoding goes through the rounding and clamping initializer too, so a cached or tampered
    /// value can never carry more precision than ~1 km.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            latitude: try container.decode(Double.self, forKey: .latitude),
            longitude: try container.decode(Double.self, forKey: .longitude))
    }

    static func round(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }

    /// "59.91" style, exactly two decimals, for URLs.
    public var latitudeString: String { String(format: "%.2f", latitude) }
    public var longitudeString: String { String(format: "%.2f", longitude) }
}

/// A place picked from city search.
public struct Place: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    /// Region and country, e.g. "Oslo, Norway".
    public var detail: String
    public var coordinate: RoundedCoordinate

    public init(id: Int, name: String, detail: String, coordinate: RoundedCoordinate) {
        self.id = id
        self.name = name
        self.detail = detail
        self.coordinate = coordinate
    }
}
