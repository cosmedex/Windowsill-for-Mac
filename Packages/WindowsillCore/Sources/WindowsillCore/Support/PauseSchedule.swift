import Foundation

/// Works out when a pause started from the menu should end.
public enum PauseSchedule {
    /// The hour (local time) at which "Pause until tomorrow" resumes.
    public static let tomorrowResumeHour = 7

    public static func oneHour(from now: Date) -> Date {
        now.addingTimeInterval(60 * 60)
    }

    /// 07:00 on the next calendar day. Resuming at midnight would start the weather while
    /// the user is (probably) asleep or wrapping up, which defeats the point of pausing.
    public static func tomorrow(from now: Date, calendar: Calendar = .current) -> Date {
        let startOfToday = calendar.startOfDay(for: now)
        guard
            let startOfTomorrow = calendar.date(byAdding: .day, value: 1, to: startOfToday),
            let resume = calendar.date(
                bySettingHour: tomorrowResumeHour, minute: 0, second: 0, of: startOfTomorrow)
        else {
            return now.addingTimeInterval(24 * 60 * 60)
        }
        return resume
    }

    public static func isPaused(until: Date?, now: Date) -> Bool {
        guard let until else { return false }
        return until > now
    }
}
