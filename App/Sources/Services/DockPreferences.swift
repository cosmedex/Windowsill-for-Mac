import Foundation
import WindowsillCore

/// Reads the Dock's own preferences to refine its estimated size and position. Direct build only:
/// it needs a read-only sandbox exception for `com.apple.dock` that the App Store doesn't allow.
/// The sandboxed fallback is `DockGeometry`'s estimate from the screen's visible frame.
enum DockPreferences {
    static func hints() -> DockHints {
        #if DIRECT
            let domain = "com.apple.dock" as CFString
            func value(_ key: String) -> Any? {
                CFPreferencesCopyAppValue(key as CFString, domain)
            }
            var hints = DockHints()
            switch value("orientation") as? String {
            case "left": hints.orientation = .left
            case "right": hints.orientation = .right
            case "bottom": hints.orientation = .bottom
            default: break
            }
            hints.autohide = value("autohide") as? Bool
            if let tile = value("tilesize") as? Double { hints.tileSize = tile }
            let apps = (value("persistent-apps") as? [Any])?.count
            let others = (value("persistent-others") as? [Any])?.count
            if let apps {
                // Finder and Trash are always there; recent apps only when shown.
                let showsRecents = value("show-recents") as? Bool ?? true
                let recents = showsRecents ? min((value("recent-apps") as? [Any])?.count ?? 0, 3) : 0
                hints.itemCount = apps + (others ?? 0) + recents + 2
            }
            return hints
        #else
            return .none
        #endif
    }
}
