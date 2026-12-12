import Foundation

/// Builds Open-Meteo requests and turns responses into validated snapshots. No networking here:
/// the app's `OpenMeteoClient` sends the requests, so this stays testable.
public enum OpenMeteo {
    public static let forecastHost = "api.open-meteo.com"
    public static let geocodingHost = "geocoding-api.open-meteo.com"

    static let currentFields = [
        "weather_code", "temperature_2m", "precipitation", "rain", "snowfall", "cloud_cover",
        "wind_speed_10m", "wind_direction_10m", "is_day", "visibility",
    ]

    /// The forecast request. Only ever takes a rounded coordinate.
    public static func forecastURL(for coordinate: RoundedCoordinate) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = forecastHost
        components.path = "/v1/forecast"
        components.queryItems = [
            URLQueryItem(name: "latitude", value: coordinate.latitudeString),
            URLQueryItem(name: "longitude", value: coordinate.longitudeString),
            URLQueryItem(name: "current", value: currentFields.joined(separator: ",")),
            URLQueryItem(name: "daily", value: "sunrise,sunset"),
            URLQueryItem(name: "forecast_days", value: "1"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "timeformat", value: "unixtime"),
            URLQueryItem(name: "wind_speed_unit", value: "kmh"),
        ]
        return components.url!
    }

    /// The city search request.
    public static func geocodingURL(query: String, language: String = "en") -> URL? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return nil }
        var components = URLComponents()
        components.scheme = "https"
        components.host = geocodingHost
        components.path = "/v1/search"
        components.queryItems = [
            URLQueryItem(name: "name", value: String(trimmed.prefix(80))),
            URLQueryItem(name: "count", value: "8"),
            URLQueryItem(name: "language", value: language),
            URLQueryItem(name: "format", value: "json"),
        ]
        return components.url
    }

    // MARK: - Decoding

    struct ForecastResponse: Decodable {
        struct Current: Decodable {
            var time: Double?
            var interval: Double?
            var weatherCode: Int?
            var temperature: Double?
            var precipitation: Double?
            var rain: Double?
            var snowfall: Double?
            var cloudCover: Double?
            var windSpeed: Double?
            var windDirection: Double?
            var isDay: Int?
            var visibility: Double?

            enum CodingKeys: String, CodingKey {
                case time, interval, precipitation, rain, snowfall, visibility
                case weatherCode = "weather_code"
                case temperature = "temperature_2m"
                case cloudCover = "cloud_cover"
                case windSpeed = "wind_speed_10m"
                case windDirection = "wind_direction_10m"
                case isDay = "is_day"
            }
        }
        struct Daily: Decodable {
            var sunrise: [Double]?
            var sunset: [Double]?
        }
        var current: Current
        var daily: Daily?
    }

    public enum DecodingFailure: Error, Equatable {
        case missingCurrentWeather
    }

    /// Decodes a forecast response, clamping every value so a broken or hostile response can't
    /// produce absurd scenes (900 km/h sideways snow, negative rain).
    public static func snapshot(
        from data: Data, coordinate: RoundedCoordinate, locationName: String?, fetchedAt: Date
    ) throws -> WeatherSnapshot {
        let response = try JSONDecoder().decode(ForecastResponse.self, from: data)
        let current = response.current
        guard let code = current.weatherCode else { throw DecodingFailure.missingCurrentWeather }

        let rain = clamp(current.rain ?? 0, 0, 200)
        let snowfall = clamp(current.snowfall ?? 0, 0, 50)
        let precipitation = clamp(current.precipitation ?? (rain + snowfall * 10), 0, 300)
        let intervalHours = clamp((current.interval ?? 900) / 3600, 0.25, 24)

        return WeatherSnapshot(
            condition: WMOCode.condition(
                code: code, rainMillimetres: rain, snowfallCentimetres: snowfall, hours: intervalHours),
            wmoCode: code,
            temperatureCelsius: clamp(current.temperature ?? 10, -90, 60),
            precipitationMillimetres: precipitation,
            rainMillimetres: rain,
            snowfallCentimetres: snowfall,
            cloudCover: clamp(current.cloudCover ?? 50, 0, 100),
            windSpeedKilometresPerHour: clamp(current.windSpeed ?? 0, 0, 250),
            windDirectionDegrees: clamp(current.windDirection ?? 0, 0, 360),
            isDay: (current.isDay ?? 1) != 0,
            visibilityMetres: clamp(current.visibility ?? 20_000, 0, 100_000),
            sunrise: response.daily?.sunrise?.first.map { Date(timeIntervalSince1970: $0) },
            sunset: response.daily?.sunset?.first.map { Date(timeIntervalSince1970: $0) },
            fetchedAt: fetchedAt,
            coordinate: coordinate,
            locationName: locationName
        )
    }

    struct GeocodingResponse: Decodable {
        struct Result: Decodable {
            var id: Int
            var name: String
            var latitude: Double
            var longitude: Double
            var country: String?
            var admin1: String?
        }
        var results: [Result]?
    }

    public static func places(from data: Data) throws -> [Place] {
        let response = try JSONDecoder().decode(GeocodingResponse.self, from: data)
        return (response.results ?? []).map { result in
            let detail = [result.admin1, result.country]
                .compactMap { $0 }
                .filter { !$0.isEmpty && $0 != result.name }
                .joined(separator: ", ")
            return Place(
                id: result.id, name: result.name, detail: detail,
                coordinate: RoundedCoordinate(latitude: result.latitude, longitude: result.longitude))
        }
    }

    static func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
        guard value.isFinite else { return low }
        return min(max(value, low), high)
    }
}

/// When to fetch next: every 15 minutes, backing off after failures.
public struct PollSchedule: Equatable, Sendable {
    public static let normalInterval: TimeInterval = 15 * 60
    static let backoffSteps: [TimeInterval] = [60, 2 * 60, 4 * 60, 8 * 60, 15 * 60]

    public private(set) var consecutiveFailures = 0

    public init() {}

    public mutating func recordSuccess() { consecutiveFailures = 0 }
    public mutating func recordFailure() { consecutiveFailures += 1 }

    public var nextDelay: TimeInterval {
        guard consecutiveFailures > 0 else { return Self.normalInterval }
        let index = min(consecutiveFailures - 1, Self.backoffSteps.count - 1)
        return Self.backoffSteps[index]
    }
}
