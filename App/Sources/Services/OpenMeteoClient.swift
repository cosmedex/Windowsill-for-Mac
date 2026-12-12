import Foundation
import WindowsillCore

/// Sends Open-Meteo requests. The only networking in the app. Uses an ephemeral session: no
/// cookies, no disk cache, nothing that identifies the user beyond what HTTPS itself reveals.
struct OpenMeteoClient: Sendable {
    enum Failure: Error {
        case badStatus(Int)
    }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.httpAdditionalHeaders = ["User-Agent": "Windowsill (macOS; open source)"]
        return URLSession(configuration: configuration)
    }()

    func forecast(for coordinate: RoundedCoordinate, locationName: String?) async throws -> WeatherSnapshot {
        let data = try await get(OpenMeteo.forecastURL(for: coordinate))
        return try OpenMeteo.snapshot(from: data, coordinate: coordinate, locationName: locationName, fetchedAt: Date())
    }

    func search(_ query: String) async throws -> [Place] {
        let language = Locale.current.language.languageCode?.identifier ?? "en"
        guard let url = OpenMeteo.geocodingURL(query: query, language: language) else { return [] }
        return try OpenMeteo.places(from: try await get(url))
    }

    private func get(_ url: URL) async throws -> Data {
        let (data, response) = try await Self.session.data(from: url)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw Failure.badStatus(http.statusCode)
        }
        return data
    }
}
