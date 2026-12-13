import CoreLocation
import Foundation
import WindowsillCore

/// Automatic location through CoreLocation. Asks for permission only when the user picks
/// Automatic, asks for city-level accuracy, and rounds every fix before anything else sees it.
@MainActor
final class LocationService: NSObject, CLLocationManagerDelegate {
    enum Status: Equatable {
        case notDetermined
        case authorized
        case denied
    }

    private let manager = CLLocationManager()
    private var waiting: [CheckedContinuation<RoundedCoordinate?, Never>] = []
    /// Identifies the current batch of waiting requests, so an old timeout can't end a newer one.
    private var batch = 0
    private var timeout: Task<Void, Never>?
    /// Called when permission changes, so the app can fall back to city search after a "no".
    var onStatusChange: (@MainActor (Status) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    var status: Status {
        switch manager.authorizationStatus {
        case .notDetermined: .notDetermined
        case .denied, .restricted: .denied
        default: .authorized
        }
    }

    /// Shows the system permission prompt if it hasn't been answered yet.
    func requestPermission() {
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
    }

    /// One rounded fix, or nil if permission is missing or no fix arrives within 20 seconds.
    func currentCoordinate() async -> RoundedCoordinate? {
        guard status == .authorized else { return nil }
        return await withCheckedContinuation { continuation in
            waiting.append(continuation)
            guard waiting.count == 1 else { return }  // joins the request already in flight
            manager.requestLocation()
            let thisBatch = batch
            timeout = Task { [weak self] in
                try? await Task.sleep(for: .seconds(20))
                guard !Task.isCancelled, let self, self.batch == thisBatch else { return }
                self.finish(with: nil)
            }
        }
    }

    private func finish(with coordinate: RoundedCoordinate?) {
        guard !waiting.isEmpty else { return }
        let pending = waiting
        waiting.removeAll()
        batch += 1
        timeout?.cancel()
        timeout = nil
        for continuation in pending { continuation.resume(returning: coordinate) }
    }

    // MARK: - CLLocationManagerDelegate (called on the main thread, where the manager was made)

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        // Round immediately: the precise location never leaves this method.
        let rounded = RoundedCoordinate(latitude: last.coordinate.latitude, longitude: last.coordinate.longitude)
        MainActor.assumeIsolated { self.finish(with: rounded) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        MainActor.assumeIsolated { self.finish(with: nil) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated {
            let status = self.status
            if status != .authorized { self.finish(with: nil) }
            self.onStatusChange?(status)
        }
    }
}
