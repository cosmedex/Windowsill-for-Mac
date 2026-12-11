import Foundation
import Observation
import WindowsillCore

/// App-wide state the menu bar and Settings read from. Owned by `WindowsillApp`.
@MainActor
@Observable
final class AppModel {
    let settings: AppSettings

    /// Forced weather from the Preview Weather menu. Not persisted: a relaunch returns to live weather.
    var previewWeather: PreviewWeather?

    // Live weather. Filled in by WeatherService in M5.
    var liveCondition: WeatherCondition?
    var liveTemperatureCelsius: Double?
    var liveIsDay = true
    var locationName: String?

    @ObservationIgnored private var resumeTask: Task<Void, Never>?

    init(settings: AppSettings) {
        self.settings = settings
        scheduleResume()
    }

    // MARK: - What the menu bar shows

    var condition: WeatherCondition? { previewWeather?.condition ?? liveCondition }
    var isDay: Bool { previewWeather?.isDay ?? liveIsDay }
    var temperatureCelsius: Double? { previewWeather?.temperatureCelsius ?? liveTemperatureCelsius }

    var symbolName: String {
        condition?.symbolName(isDay: isDay) ?? WeatherCondition.placeholderSymbolName
    }

    var temperatureText: String? {
        guard settings.showsTemperatureInMenuBar, let temperatureCelsius else { return nil }
        return TemperatureFormatter.string(celsius: temperatureCelsius, unit: settings.temperatureUnit)
    }

    /// First line of the menu, e.g. "Snow · Oslo" or "Previewing heavy snow".
    var statusLine: String {
        if let previewWeather {
            return "Previewing \(previewWeather.displayName.lowercased())"
        }
        guard let liveCondition else { return "Waiting for weather…" }
        if let locationName {
            return "\(liveCondition.displayName) · \(locationName)"
        }
        return liveCondition.displayName
    }

    // MARK: - Pausing

    var isPaused: Bool { PauseSchedule.isPaused(until: settings.pausedUntil, now: .now) }

    func pauseForOneHour() { pause(until: PauseSchedule.oneHour(from: .now)) }
    func pauseUntilTomorrow() { pause(until: PauseSchedule.tomorrow(from: .now)) }

    func resume() {
        resumeTask?.cancel()
        settings.pausedUntil = nil
    }

    private func pause(until date: Date) {
        settings.pausedUntil = date
        scheduleResume()
    }

    /// Clears the pause when it ends, so observers see the change without polling.
    private func scheduleResume() {
        resumeTask?.cancel()
        guard let until = settings.pausedUntil else { return }
        guard until > .now else {
            settings.pausedUntil = nil
            return
        }
        resumeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(until.timeIntervalSinceNow))
            guard !Task.isCancelled else { return }
            self?.settings.pausedUntil = nil
        }
    }
}
