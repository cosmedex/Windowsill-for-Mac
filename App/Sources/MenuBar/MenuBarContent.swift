import AppKit
import SwiftUI
import WindowsillCore

/// The status item's menu. Rendered as a native NSMenu (`.menuBarExtraStyle(.menu)`),
/// so only Button, Toggle, Picker, Menu, Text and Divider are used.
struct MenuBarContent: View {
    @Bindable var model: AppModel
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openURL) private var openURL

    var body: some View {
        @Bindable var settings = model.settings

        Text(model.statusLine)

        if model.isPaused, let until = model.settings.pausedUntil {
            Text("Paused until \(until.formatted(pauseFormat(for: until)))")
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

        Picker("Preview Weather", selection: $model.previewWeather) {
            Text("Off (Live Weather)").tag(PreviewWeather?.none)
            Divider()
            ForEach(PreviewWeather.allCases) { Text($0.displayName).tag(PreviewWeather?.some($0)) }
        }

        Toggle("Show Debug Overlay", isOn: $settings.showsDebugOverlay)

        Divider()

        Button("Settings…") { showSettings() }
            .keyboardShortcut(",")
        Button("Support Windowsill…") { openURL(AppLinks.support) }

        Divider()

        Button("Quit Windowsill") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }

    /// Agent apps (LSUIElement) aren't active, so the Settings window would open behind
    /// the frontmost app. Activate first, then open, then bring it forward once it exists.
    private func showSettings() {
        NSApp.activate()
        openSettings()
        Task { @MainActor in
            await Task.yield()
            NSApp.activate()
            NSApp.windows
                .first(where: { $0.identifier?.rawValue.contains("Settings") == true })?
                .makeKeyAndOrderFront(nil)
        }
    }

    private func pauseFormat(for date: Date) -> Date.FormatStyle {
        Calendar.current.isDateInToday(date)
            ? .dateTime.hour().minute()
            : .dateTime.weekday(.wide).hour().minute()
    }
}
