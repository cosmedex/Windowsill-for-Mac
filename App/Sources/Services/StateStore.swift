import Foundation
import WindowsillCore

/// Small JSON files in the app's sandbox container (Application Support/Windowsill): the last
/// weather, so the scene restores instantly at launch, and each display's settled snow.
enum StateStore {
    private static var directory: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { return nil }
        let url = base.appendingPathComponent("Windowsill", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func url(_ name: String) -> URL? {
        directory?.appendingPathComponent(name)
    }

    static func save<T: Encodable>(_ value: T, as name: String) {
        guard let url = url(name), let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: url, options: .atomic)
    }

    static func load<T: Decodable>(_ type: T.Type, from name: String) -> T? {
        // Check the size before reading: a corrupt or tampered cache shouldn't be loaded whole.
        guard let url = url(name),
            let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int,
            size < 2_000_000, let data = try? Data(contentsOf: url)
        else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    // MARK: - Weather

    static func saveWeather(_ snapshot: WeatherSnapshot) { save(snapshot, as: "weather.json") }
    static func loadWeather() -> WeatherSnapshot? { load(WeatherSnapshot.self, from: "weather.json") }

    // MARK: - Settled snow, per display

    struct SavedPile: Codable {
        var width: Float
        var dockEdge: String
        var heights: [Float]
        var savedAt: Date
    }

    static func savePiles(_ piles: [String: SavedPile]) { save(piles, as: "piles.json") }
    static func loadPiles() -> [String: SavedPile] { load([String: SavedPile].self, from: "piles.json") ?? [:] }
}
