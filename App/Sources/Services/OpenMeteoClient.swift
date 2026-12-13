import Foundation
import WindowsillCore

/// Sends Open-Meteo requests. The only networking in the app. Uses an ephemeral session: no
/// cookies, no disk cache, nothing that identifies the user beyond what HTTPS itself reveals.
struct OpenMeteoClient: Sendable {
    enum Failure: Error {
        case badStatus(Int)
        case tooLarge
    }

    /// Real responses are a few kilobytes; anything near this is wrong or hostile.
    static let maximumResponseBytes = 512 * 1024

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 30
        configuration.tlsMinimumSupportedProtocolVersion = .TLSv12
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

    /// Streams the body and stops as soon as it passes the cap, so an oversized or endless
    /// response can't fill memory (checking after `data(from:)` would buffer all of it first).
    private func get(_ url: URL) async throws -> Data {
        let (bytes, response) = try await Self.session.bytes(from: url)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw Failure.badStatus(http.statusCode)
        }
        guard response.expectedContentLength <= Int64(Self.maximumResponseBytes) else { throw Failure.tooLarge }
        var data = Data()
        data.reserveCapacity(max(Int(response.expectedContentLength), 16 * 1024))
        for try await byte in bytes {
            data.append(byte)
            if data.count > Self.maximumResponseBytes { throw Failure.tooLarge }
        }
        return data
    }
}
