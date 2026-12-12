import Foundation

#if DIRECT
    import Sparkle

    /// Sparkle updates for the Direct build. Stays off until the release keys exist: without a
    /// public EdDSA key in Info.plist, Sparkle would show an error at every launch.
    @MainActor
    final class Updater {
        private let controller: SPUStandardUpdaterController?

        init() {
            let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ?? ""
            let feed = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String ?? ""
            if key.isEmpty || feed.isEmpty {
                controller = nil
            } else {
                controller = SPUStandardUpdaterController(
                    startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
            }
        }

        var isAvailable: Bool { controller != nil }

        func checkForUpdates() {
            controller?.checkForUpdates(nil)
        }
    }
#else
    /// The App Store updates the App Store build.
    @MainActor
    final class Updater {
        var isAvailable: Bool { false }
        func checkForUpdates() {}
    }
#endif
