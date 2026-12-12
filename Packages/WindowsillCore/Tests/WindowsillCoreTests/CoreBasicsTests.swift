import Foundation
import Testing

@testable import WindowsillCore

@Suite("Temperature formatting")
struct TemperatureFormatterTests {
    @Test func celsiusRoundsToWholeDegrees() {
        #expect(TemperatureFormatter.string(celsius: 21.4, unit: .celsius) == "21°")
        #expect(TemperatureFormatter.string(celsius: 21.5, unit: .celsius) == "22°")
    }

    @Test func negativeUsesTrueMinusSign() {
        #expect(TemperatureFormatter.string(celsius: -3.2, unit: .celsius) == "\u{2212}3°")
    }

    @Test func neverShowsNegativeZero() {
        #expect(TemperatureFormatter.string(celsius: -0.4, unit: .celsius) == "0°")
    }

    @Test func convertsToFahrenheit() {
        #expect(TemperatureFormatter.string(celsius: 0, unit: .fahrenheit) == "32°")
        #expect(TemperatureFormatter.string(celsius: -40, unit: .fahrenheit) == "\u{2212}40°")
        #expect(TemperatureFormatter.string(celsius: 100, unit: .fahrenheit) == "212°")
    }

    @Test func systemPreferenceFollowsMacOS() {
        #expect(TemperatureUnitPreference.system.resolved(systemUnit: .fahrenheit) == .fahrenheit)
        #expect(TemperatureUnitPreference.system.resolved(systemUnit: .celsius) == .celsius)
    }

    @Test func explicitPreferenceOverridesMacOS() {
        #expect(TemperatureUnitPreference.celsius.resolved(systemUnit: .fahrenheit) == .celsius)
        #expect(TemperatureUnitPreference.fahrenheit.resolved(systemUnit: .celsius) == .fahrenheit)
    }
}

@Suite("Pause schedule")
struct PauseScheduleTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Oslo")!
        return calendar
    }

    private func date(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
    }

    @Test func oneHourIsSixtyMinutes() {
        let now = date(2026, 12, 11, 14, 5)
        #expect(PauseSchedule.oneHour(from: now).timeIntervalSince(now) == 3600)
    }

    @Test func tomorrowResumesAtSevenNextDay() {
        let now = date(2026, 12, 11, 23, 30)
        #expect(PauseSchedule.tomorrow(from: now, calendar: calendar) == date(2026, 12, 12, 7, 0))
    }

    @Test func tomorrowJustAfterMidnightStillMeansNextDay() {
        let now = date(2026, 12, 12, 0, 15)
        #expect(PauseSchedule.tomorrow(from: now, calendar: calendar) == date(2026, 12, 13, 7, 0))
    }

    @Test func tomorrowCrossesYearEnd() {
        let now = date(2026, 12, 31, 18, 0)
        #expect(PauseSchedule.tomorrow(from: now, calendar: calendar) == date(2027, 1, 1, 7, 0))
    }

    @Test func isPausedOnlyBeforeTheEndDate() {
        let now = date(2026, 12, 11, 12, 0)
        #expect(PauseSchedule.isPaused(until: nil, now: now) == false)
        #expect(PauseSchedule.isPaused(until: now.addingTimeInterval(1), now: now))
        #expect(PauseSchedule.isPaused(until: now, now: now) == false)
    }
}

@Suite("Forced weather")
struct ForcedWeatherTests {
    @Test func everyChoiceMapsToACondition() {
        for choice in ForcedWeather.allCases {
            #expect(!choice.condition.symbolName().isEmpty)
        }
    }

    @Test func menuTitlesAreTitleCase() {
        #expect(ForcedWeather.heavySnow.menuTitle == "Heavy Snow")
        #expect(ForcedWeather.clear.menuTitle == "Clear Night")
    }

    @Test func rawValuesAreStableForPersistence() {
        // Stored in UserDefaults: renaming a case would silently drop users' choices.
        let stored = ["snow", "heavySnow", "rain", "drizzle", "storm", "sun", "fog", "clear"]
        #expect(ForcedWeather.allCases.map(\.rawValue) == stored)
    }

    @Test func sunIsDayAndClearIsNight() {
        #expect(ForcedWeather.sun.isDay)
        #expect(ForcedWeather.clear.isDay == false)
        #expect(ForcedWeather.clear.condition.symbolName(isDay: false) == "moon.stars")
    }
}
