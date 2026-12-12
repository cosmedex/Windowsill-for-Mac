import AppKit
import SwiftUI
import WindowsillCore

/// The status item's menu. Rendered as a native NSMenu (`.menuBarExtraStyle(.menu)`),
/// so only Button, Toggle, Picker, Menu, Text and Divider are used.
struct MenuBarContent: View {
    let model: AppModel
    @Environment(\.openURL) private var openURL

    var body: some View {
        @Bindable var settings = model.settings

        Text(model.statusLine)

        if !settings.hasLocation && settings.forcedWeather == nil {
            Button("Choose a Location…") { model.showWelcome() }
        }

        if model.isPaused, let until = settings.pausedUntil {
            Text("Paused until \(until.formatted(pauseFormat(for: until)))")
        }

        // Second in the menu on purpose: choosing the weather is a feature, not a debug tool.
        Picker("Weather", selection: $settings.forcedWeather) {
            Text("Live").tag(ForcedWeather?.none)
            Divider()
            ForEach(ForcedWeather.allCases) { Text($0.menuTitle).tag(ForcedWeather?.some($0)) }
        }

        Divider()

        if model.isPaused {
            Button("Resume") { model.resume() }
        } else {
            Button("Pause for 1 Hour") { model.pauseForOneHour() }
            Button("Pause Until Tomorrow") { model.pauseUntilTomorrow() }
        }

        Divider()

        Picker("Intensity", selection: $settings.intensity) {
            ForEach(Intensity.allCases) { Text($0.displayName).tag($0) }
        }

        Picker("Mode", selection: $settings.layerMode) {
            ForEach(LayerMode.allCases) { Text($0.displayName).tag($0) }
        }

        #if DEBUG
            Toggle("Show Debug Overlay", isOn: $settings.showsDebugOverlay)
        #endif

        Divider()

        Button("Settings…") { model.showSettings() }
            .keyboardShortcut(",")

        if model.updater.isAvailable {
            Button("Check for Updates…") { model.updater.checkForUpdates() }
        }

        #if DIRECT
            // App Store builds can't link to external tips or donations (guideline 3.1.1).
            Button("Support Windowsill…") { openURL(AppLinks.support) }
        #endif

        Divider()

        Button("Quit Windowsill") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }

    private func pauseFormat(for date: Date) -> Date.FormatStyle {
        Calendar.current.isDateInToday(date)
            ? .dateTime.hour().minute()
            : .dateTime.weekday(.wide).hour().minute()
    }
}
