import SwiftUI
import WindowsillCore

/// First launch: "Where's your window?" Location or a city, open at login (off by default).
struct WelcomeView: View {
    let model: AppModel
    @State private var launchAtLogin = LaunchAtLogin()
    @State private var opensAtLogin = false

    private var chosenLocation: String? {
        switch model.settings.locationMode {
        case .manual: model.settings.place.map { [$0.name, $0.detail].filter { !$0.isEmpty }.joined(separator: ", ") }
        case .automatic: model.locationStatus == .denied ? nil : "Your current location"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Where’s your window?")
                    .font(.title.weight(.semibold))
                Text("Windowsill shows the weather outside, quietly, on your desktop. Choose where to look.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 10) {
                Button {
                    model.useAutomaticLocation()
                } label: {
                    Label("Use My Location", systemImage: "location")
                }
                .controlSize(.large)
                Text("Your location is rounded to about 1 km before it leaves your Mac.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if model.locationStatus == .denied {
                    Text("Location access is off. Search for your city instead.")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Or choose a city").font(.headline)
                CitySearchView(model: model)
            }

            if let chosenLocation {
                Label(chosenLocation, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }

            Divider()

            HStack {
                Toggle("Open Windowsill at login", isOn: $opensAtLogin)
                Spacer()
                Button("Not Now") { finish() }
                Button("Done") { finish() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(chosenLocation == nil)
            }
        }
        .padding(24)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func finish() {
        if opensAtLogin { launchAtLogin.setEnabled(true) }
        model.finishWelcome()
    }
}
