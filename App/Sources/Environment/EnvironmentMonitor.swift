import AppKit
import CoreGraphics
import Foundation
import IOKit.ps
import WindowsillCore

/// Watches everything that decides whether weather should be drawn: screen lock, display sleep,
/// power source, Low Power Mode, thermal state, Reduce Motion, and (by polling window bounds,
/// which needs no Screen Recording permission) how much of each desktop app windows cover.
@MainActor
final class EnvironmentMonitor: NSObject {
    /// App windows on one display, front to back, in points from that display's top-left.
    struct DisplayWindows {
        var frames: [WindowFrame] = []
        var visibleFraction: Double = 1
        var frontmostIsFullScreen = false
    }

    private(set) var global = EnvironmentState()
    private(set) var windowsByDisplay: [CGDirectDisplayID: DisplayWindows] = [:]
    var onChange: (() -> Void)?
    /// Overlay mode needs exact window frames (for snow on window tops); Desktop mode only needs
    /// how much of the desktop is covered, so frame-only changes don't wake anything there.
    var tracksWindowFrames = false
    /// Called when the Mac wakes from sleep (to refresh the weather).
    var onWake: (() -> Void)?

    private var powerTimer: Timer?
    private var windowTimer: Timer?

    func start() {
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(
            self, selector: #selector(screensDidSleep), name: NSWorkspace.screensDidSleepNotification, object: nil)
        workspace.addObserver(
            self, selector: #selector(screensDidWake), name: NSWorkspace.screensDidWakeNotification, object: nil)
        workspace.addObserver(
            self, selector: #selector(systemDidWake), name: NSWorkspace.didWakeNotification, object: nil)
        workspace.addObserver(
            self, selector: #selector(systemDidWake), name: NSWorkspace.sessionDidBecomeActiveNotification,
            object: nil)
        workspace.addObserver(
            self, selector: #selector(accessibilityChanged),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        workspace.addObserver(
            self, selector: #selector(windowsMayHaveChanged), name: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil)
        workspace.addObserver(
            self, selector: #selector(windowsMayHaveChanged), name: NSWorkspace.didActivateApplicationNotification,
            object: nil)

        let distributed = DistributedNotificationCenter.default()
        distributed.addObserver(
            self, selector: #selector(screenLocked), name: Notification.Name("com.apple.screenIsLocked"), object: nil)
        distributed.addObserver(
            self, selector: #selector(screenUnlocked), name: Notification.Name("com.apple.screenIsUnlocked"),
            object: nil)

        NotificationCenter.default.addObserver(
            self, selector: #selector(powerStateChanged), name: .NSProcessInfoPowerStateDidChange, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(powerStateChanged), name: ProcessInfo.thermalStateDidChangeNotification,
            object: nil)

        global.reduceMotion = Self.reduceMotion
        readPowerState()

        // Power source has no cheap notification in the sandbox; a slow poll is plenty.
        powerTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.readPowerState() }
        }
        // Window coverage changes as windows move; two seconds is responsive enough to stop
        // drawing soon after the desktop is covered, and costs well under a millisecond.
        windowTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.readWindows() }
        }
        readWindows()
    }

    func setUserPaused(_ paused: Bool) {
        guard global.userPaused != paused else { return }
        global.userPaused = paused
        onChange?()
    }

    /// The full state for one display, combining global state with that display's coverage.
    func state(for displayID: CGDirectDisplayID?, occluded: Bool, desktopMode: Bool) -> EnvironmentState {
        var state = global
        state.occluded = occluded
        if let displayID, let windows = windowsByDisplay[displayID] {
            state.frontmostAppIsFullScreen = windows.frontmostIsFullScreen
            // Coverage only matters in Desktop mode, where windows hide the weather.
            state.visibleFraction = desktopMode ? windows.visibleFraction : 1
        }
        return state
    }

    // MARK: - Notifications

    @objc private func screensDidSleep() { update { $0.displayAsleep = true } }
    @objc private func screensDidWake() {
        readSessionState()
        onWake?()
    }

    @objc private func systemDidWake() {
        readSessionState()
        readPowerState()
        readWindows()
        onWake?()
    }
    @objc private func screenLocked() { update { $0.screenLocked = true } }
    @objc private func screenUnlocked() { update { $0.screenLocked = false } }

    @objc private func accessibilityChanged() {
        update { $0.reduceMotion = Self.reduceMotion }
    }

    @objc private nonisolated func powerStateChanged() {
        // Posted on arbitrary threads; hop to the main actor.
        Task { @MainActor [weak self] in self?.readPowerState() }
    }

    @objc private func windowsMayHaveChanged() {
        readWindows()
    }

    /// Reduce Motion, unless the screenshot-only launch option `-demo.ignoreReduceMotion YES` is set
    /// (CI's Macs have Reduce Motion on, which would leave screenshots without falling weather).
    static var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            && !UserDefaults.standard.bool(forKey: "demo.ignoreReduceMotion")
    }

    private func update(_ change: (inout EnvironmentState) -> Void) {
        let before = global
        change(&global)
        if global != before { onChange?() }
    }

    private func readPowerState() {
        let process = ProcessInfo.processInfo
        let thermal: ThermalLevel =
            switch process.thermalState {
            case .nominal: .nominal
            case .fair: .fair
            case .serious: .serious
            case .critical: .critical
            @unknown default: .nominal
            }
        let onBattery = Self.isOnBattery()
        let wasLowPower = global.lowPowerMode
        defer { if wasLowPower && !global.lowPowerMode { onWake?() } }
        update {
            $0.lowPowerMode = process.isLowPowerModeEnabled
            $0.thermal = thermal
            $0.onBattery = onBattery
        }
    }

    static func isOnBattery() -> Bool {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
            let type = IOPSGetProvidingPowerSourceType(snapshot)?.takeUnretainedValue()
        else { return false }
        return (type as String) == "Battery Power"
    }

    // MARK: - Window coverage

    /// Asks macOS directly whether the screen is locked or the displays are asleep. Notifications
    /// alone aren't enough: one missed across a sleep would leave the weather paused for good.
    private func readSessionState() {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        let locked = session?["CGSSessionScreenIsLocked"] as? Bool ?? false
        let asleep = CGDisplayIsAsleep(CGMainDisplayID()) != 0
        update {
            $0.screenLocked = locked
            $0.displayAsleep = asleep
        }
    }

    private func readWindows() {
        readSessionState()
        // While nothing can draw for reasons windows don't affect, don't walk the window list.
        if global.userPaused || global.screenLocked || global.displayAsleep || global.lowPowerMode { return }
        let next = Self.windowsByDisplay()
        let changed =
            next.count != windowsByDisplay.count
            || next.contains { id, value in
                guard let old = windowsByDisplay[id] else { return true }
                return abs(old.visibleFraction - value.visibleFraction) > 0.01
                    || old.frontmostIsFullScreen != value.frontmostIsFullScreen
                    || (tracksWindowFrames && old.frames != value.frames)
            }
        windowsByDisplay = next
        if changed { onChange?() }
    }

    /// Reads on-screen app window bounds (no titles or contents: those would need Screen Recording).
    static func windowsByDisplay() -> [CGDirectDisplayID: DisplayWindows] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return [:] }
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let frontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier

        struct Info {
            var id: Int
            var pid: pid_t
            var bounds: CGRect
        }
        let windows: [Info] = list.compactMap { entry in
            guard
                (entry[kCGWindowLayer as String] as? Int) == 0,
                let pid = entry[kCGWindowOwnerPID as String] as? pid_t, pid != ownPID,
                let boundsDictionary = entry[kCGWindowBounds as String] as? NSDictionary,
                let bounds = CGRect(dictionaryRepresentation: boundsDictionary as CFDictionary),
                bounds.width > 60, bounds.height > 40,
                (entry[kCGWindowAlpha as String] as? Double ?? 1) > 0.1
            else { return nil }
            return Info(id: entry[kCGWindowNumber as String] as? Int ?? 0, pid: pid, bounds: bounds)
        }

        var result: [CGDirectDisplayID: DisplayWindows] = [:]
        for screen in NSScreen.screens {
            guard let displayID = screen.displayID else { continue }
            // CGWindow bounds are in global coordinates with the origin at the top-left of the main display.
            let displayBounds = CGDisplayBounds(displayID)
            var display = DisplayWindows()
            var rects: [CGRect] = []
            for window in windows where window.bounds.intersects(displayBounds) {
                let local = window.bounds.offsetBy(dx: -displayBounds.minX, dy: -displayBounds.minY)
                rects.append(local)
                display.frames.append(
                    WindowFrame(id: window.id, minX: local.minX, minY: local.minY, maxX: local.maxX, maxY: local.maxY))
                if window.pid == frontmostPID && window.bounds.insetBy(dx: -1, dy: -1).contains(displayBounds) {
                    display.frontmostIsFullScreen = true
                }
            }
            display.visibleFraction = uncoveredFraction(of: displayBounds.size, by: rects)
            result[displayID] = display
        }
        return result
    }

    /// Samples a coarse grid: plenty to tell "covered" from "visible".
    static func uncoveredFraction(of size: CGSize, by rects: [CGRect]) -> Double {
        guard !rects.isEmpty, size.width > 0, size.height > 0 else { return 1 }
        let columns = 32
        let rows = 20
        var uncovered = 0
        for row in 0..<rows {
            for column in 0..<columns {
                let point = CGPoint(
                    x: (Double(column) + 0.5) / Double(columns) * size.width,
                    y: (Double(row) + 0.5) / Double(rows) * size.height)
                if !rects.contains(where: { $0.contains(point) }) { uncovered += 1 }
            }
        }
        return Double(uncovered) / Double(columns * rows)
    }
}
