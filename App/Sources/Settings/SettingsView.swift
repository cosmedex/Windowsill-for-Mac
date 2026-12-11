import AppKit
import Combine
import SwiftUI
import WindowsillCore

struct SettingsView: View {
    let model: AppModel

    var body: some View {
        TabView {
            GeneralSettingsPane(settings: model.settings)
                .tabItem { Label("General", systemImage: "gearshape") }
            WeatherSettingsPane(settings: model.settings)
                .tabItem { Label("Weather", systemImage: "cloud.snow") }
            PowerSettingsPane(settings: model.settings)
                .tabItem { Label("Power", systemImage: "battery.75percent") }
            DisplaysSettingsPane(settings: model.settings)
                .tabItem { Label("Displays", systemImage: "display.2") }
            AdvancedSettingsPane(settings: model.settings)
                .tabItem { Label("Advanced", systemImage: "slider.horizontal.3") }
            AboutSettingsPane()
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - General

private struct GeneralSettingsPane: View {
    @Bindable var settings: AppSettings
    @State private var launchAtLogin = LaunchAtLogin()

    var body: some View {
        Form {
            Section("Location") {
                Picker("Location", selection: $settings.locationMode) {
                    ForEach(LocationMode.allCases) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.radioGroup)

                if settings.locationMode == .manual {
                    TextField("City", text: $settings.manualCityName, prompt: Text("Search for a city"))
                } else {
                    Text(SettingsCopy.automaticLocation)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                // City search (Open-Meteo geocoding) and the permission flow arrive in milestone 5.
            }

            Section("Menu Bar") {
                Picker("Units", selection: $settings.temperatureUnit) {
                    ForEach(TemperatureUnit.allCases) { Text($0.displayName).tag($0) }
                }
                Toggle("Show temperature in the menu bar", isOn: $settings.showsTemperatureInMenuBar)
            }

            Section("Startup") {
                Toggle(
                    "Open Windowsill at login",
                    isOn: Binding(
                        get: { launchAtLogin.isEnabled },
                        set: { launchAtLogin.setEnabled($0) }))
                if launchAtLogin.needsApproval {
                    HStack {
                        Text("Approve Windowsill in Login Items to finish.")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Open Login Items…") { launchAtLogin.openLoginItemsSettings() }
                    }
                }
                if let error = launchAtLogin.lastError {
                    Text(error).font(.callout).foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { launchAtLogin.refresh() }
    }
}

// MARK: - Weather

private struct WeatherSettingsPane: View {
    @Bindable var settings: AppSettings

    var body: some View {
        Form {
            Section {
                Picker("Intensity", selection: $settings.intensity) {
                    ForEach(Intensity.allCases) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
            } footer: {
                Text("Subtle is the default. If you notice Windowsill while you work, it’s too much.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Layer", selection: $settings.layerMode) {
                    ForEach(LayerMode.allCases) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
            } footer: {
                Text(layerModeExplanation)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section("Effects") {
                ForEach(EffectKind.allCases) { effect in
                    Toggle(
                        isOn: Binding(
                            get: { settings.isEffectEnabled(effect) },
                            set: { settings.setEffect(effect, enabled: $0) })
                    ) {
                        Text(effect.displayName)
                        if !effect.isAvailable {
                            Text("Coming later")
                        }
                    }
                    .disabled(!effect.isAvailable)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var layerModeExplanation: String {
        switch settings.layerMode {
        case .desktop:
            "Weather stays on your desktop, behind every window, like part of the wallpaper."
        case .overlay:
            "Weather falls over your windows but never takes clicks. The Dock stays in front."
        }
    }
}

// MARK: - Power

private struct PowerSettingsPane: View {
    @Bindable var settings: AppSettings

    var body: some View {
        Form {
            Section {
                Picker("On battery, limit to", selection: $settings.batteryFrameRate) {
                    ForEach(BatteryFrameRate.allCases) { Text($0.displayName).tag($0) }
                }
                Picker("In Low Power Mode", selection: $settings.lowPowerBehavior) {
                    ForEach(LowPowerBehavior.allCases) { Text($0.displayName).tag($0) }
                }
            } footer: {
                Text(SettingsCopy.alwaysPauses)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Displays

private struct DisplaysSettingsPane: View {
    @Bindable var settings: AppSettings
    @State private var displays = DisplayIdentity.current()

    var body: some View {
        Form {
            Section("Show weather on") {
                ForEach(displays) { display in
                    Toggle(
                        isOn: Binding(
                            get: { settings.isDisplayEnabled(display.id) },
                            set: { settings.setDisplay(display.id, enabled: $0) })
                    ) {
                        Text(display.name)
                        if display.isMain {
                            Text("Main display")
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onReceive(
            NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
        ) { _ in
            displays = DisplayIdentity.current()
        }
    }
}

// MARK: - Advanced

private struct AdvancedSettingsPane: View {
    @Bindable var settings: AppSettings

    var body: some View {
        Form {
            Section {
                Toggle("Show debug overlay", isOn: $settings.showsDebugOverlay)
            } footer: {
                Text(SettingsCopy.debugOverlay)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - About

private struct AboutSettingsPane: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "Version \(short) (\(build))"
    }

    var body: some View {
        VStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)
            Text("Windowsill")
                .font(.title2.weight(.semibold))
            Text(version)
                .font(.callout)
                .foregroundStyle(.secondary)
            Text("The weather outside, quietly on your desktop.\nFree and open source.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            HStack(spacing: 16) {
                Link("GitHub", destination: AppLinks.repository)
                Link("Support Windowsill", destination: AppLinks.support)
            }
            .padding(.top, 4)
            Link("Weather data by Open-Meteo.com (CC BY 4.0)", destination: AppLinks.openMeteo)
                .font(.footnote)
                .padding(.top, 8)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Copy

/// Longer Settings copy, kept here so the view code stays readable.
private enum SettingsCopy {
    static let automaticLocation = """
        Windowsill asks for your location only when you choose Automatic. \
        Coordinates are rounded to about 1 km before they’re sent.
        """
    static let alwaysPauses = """
        Windowsill always stops drawing when it’s covered, when a full-screen app is in front, \
        and when your screen is locked or asleep.
        """
    static let debugOverlay = """
        Draws frame rate, particle count, the current condition and the detected Dock area \
        on every display.
        """
}
