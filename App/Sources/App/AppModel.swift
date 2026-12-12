import Foundation
import Observation
import WindowsillCore

/// App-wide state the menu bar and Settings read from. Owned by `WindowsillApp`.
@MainActor
@Observable
final class AppModel {
    let settings: AppSettings

    // Live weather. Filled in by WeatherService in M5.
    var liveCondition: WeatherCondition?
    var liveTemperatureCelsius: Double?
    var liveIsDay = true
    var locationName: String?

    @ObservationIgnored private var resumeTask: Task<Void, Never>?
    @ObservationIgnored private lazy var settingsWindow = SettingsWindowController(model: self)

    init(settings: AppSettings) {
        self.settings = settings
        scheduleResume()
    }

    // MARK: - What the menu bar shows

    var forcedWeather: ForcedWeather? { settings.forcedWeather }

    var condition: WeatherCondition? { forcedWeather?.condition ?? liveCondition }
    var isDay: Bool { forcedWeather?.isDay ?? liveIsDay }
    /// Only ever a real reading. Forced weather has no temperature of its own.
    var temperatureCelsius: Double? { liveTemperatureCelsius }

    var symbolName: String {
        condition?.symbolName(isDay: isDay) ?? WeatherCondition.placeholderSymbolName
    }

    /// The menu bar mirrors what's on screen: a forced weather shows its symbol alone, because the
    /// real temperature outside wouldn't match the weather being shown.
    var temperatureText: String? {
        guard forcedWeather == nil, settings.showsTemperatureInMenuBar, let temperatureCelsius else { return nil }
        return TemperatureFormatter.string(celsius: temperatureCelsius, unit: settings.temperatureUnit)
    }

    /// First line of the menu, e.g. "Snow · Oslo" or "Heavy snow · chosen by you".
    var statusLine: String {
        if let forcedWeather {
            return "\(forcedWeather.displayName) · chosen by you"
        }
        guard let liveCondition else { return "Waiting for weather…" }
        if let locationName {
            return "\(liveCondition.displayName) · \(locationName)"
        }
        return liveCondition.displayName
    }

    // MARK: - Settings window

    func showSettings() {
        settingsWindow.show()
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
