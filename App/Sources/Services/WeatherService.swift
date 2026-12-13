import Foundation
import WindowsillCore

/// Fetches the current weather every 15 minutes (backing off after failures), caches the last
/// result to disk, and skips fetching while nobody would see the result.
@MainActor
final class WeatherService {
    enum Problem: Equatable {
        case noLocation
        case locationDenied
        case unreachable
    }

    private let client = OpenMeteoClient()
    private var schedule = PollSchedule()
    private var loop: Task<Void, Never>?
    private var wakeUp: CheckedContinuation<Void, Never>?
    private var sleepID = 0
    private var sleepTimer: Task<Void, Never>?
    /// A refresh asked for while a fetch was in flight: fetch again right after it.
    private var refreshRequested = false
    /// Bumped on every refresh request, so a response for an outdated request is dropped.
    private var generation = 0

    /// Where to fetch for, or nil if no location is available.
    var locate: @MainActor () async -> (RoundedCoordinate, String?)? = { nil }
    /// Whether fetching is worthwhile right now (not paused, asleep or in Low Power Mode).
    var shouldFetch: @MainActor () -> Bool = { true }
    var onSnapshot: @MainActor (WeatherSnapshot) -> Void = { _ in }
    var onProblem: @MainActor (Problem?) -> Void = { _ in }
    var locationDenied: @MainActor () -> Bool = { false }

    func start() {
        guard loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.fetchIfUseful()
                if self.refreshRequested {
                    self.refreshRequested = false
                    continue
                }
                await self.sleep(seconds: self.schedule.nextDelay)
            }
        }
    }

    /// Fetches now (after a location change, waking up, or coming back online).
    func refreshNow() {
        schedule.recordSuccess()
        generation += 1
        if let pending = wakeUp {
            wakeUp = nil
            sleepTimer?.cancel()
            pending.resume()
        } else {
            // A fetch is in flight (maybe for the old city): fetch again as soon as it finishes.
            refreshRequested = true
        }
    }

    private func fetchIfUseful() async {
        guard shouldFetch() else { return }
        guard let located = await locate() else {
            onProblem(locationDenied() ? .locationDenied : .noLocation)
            return
        }
        let (coordinate, name) = located
        let requestGeneration = generation
        do {
            let snapshot = try await client.forecast(for: coordinate, locationName: name)
            // The location changed while this was in flight: its answer is for the wrong place.
            guard requestGeneration == generation else { return }
            schedule.recordSuccess()
            StateStore.saveWeather(snapshot)
            onProblem(nil)
            onSnapshot(snapshot)
        } catch {
            schedule.recordFailure()
            onProblem(.unreachable)
        }
    }

    private func sleep(seconds: TimeInterval) async {
        sleepID += 1
        let id = sleepID
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            wakeUp = continuation
            sleepTimer = Task { [weak self] in
                try? await Task.sleep(for: .seconds(seconds))
                // A refresh may have woken this sleep early and a newer one begun: leave that alone.
                guard let self, self.sleepID == id, let pending = self.wakeUp else { return }
                self.wakeUp = nil
                pending.resume()
            }
        }
    }

    /// City search for Settings and the welcome panel.
    func search(_ query: String) async -> [Place] {
        (try? await client.search(query)) ?? []
    }
}
