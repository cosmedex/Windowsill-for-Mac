import AppKit
import CoreGraphics

/// A display as Settings lists it. `id` is the display's UUID, which (unlike CGDirectDisplayID)
/// stays the same across reboots and reconnects, so per-display choices survive.
struct DisplayIdentity: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let isMain: Bool

    @MainActor
    static func current() -> [DisplayIdentity] {
        NSScreen.screens.compactMap { screen in
            guard let uuid = screen.displayUUID else { return nil }
            return DisplayIdentity(id: uuid, name: screen.localizedName, isMain: screen == NSScreen.main)
        }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }

    /// Stable identifier for persisting per-display settings.
    var displayUUID: String? {
        guard
            let displayID,
            let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue(),
            let string = CFUUIDCreateString(nil, uuid)
        else { return nil }
        return string as String
    }
}
