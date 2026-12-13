import AppKit
import SwiftUI
import WindowsillCore

/// First launch, in two steps on a frosted pane:
/// 1. "Where's your window?": location or a city, with a small live window onto that weather.
/// 2. "How much weather?": Subtle, Medium or Full, applied to the real desktop as you choose.
struct WelcomeView: View {
    let model: AppModel
    @State private var launchAtLogin = LaunchAtLogin()
    @State private var opensAtLogin = false
    @State private var step = Step.place

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Step { case place, feel }

    private var chosenLocation: String? {
        switch model.settings.locationMode {
        case .manual: model.settings.place.map { [$0.name, $0.detail].filter { !$0.isEmpty }.joined(separator: ", ") }
        case .automatic: model.locationStatus == .denied ? nil : "Your current location"
        }
    }

    /// "It’s −2° and snowing in Oslo." once real weather has arrived.
    private var weatherLine: String? {
        guard let snapshot = model.liveSnapshot else { return nil }
        let temperature = TemperatureFormatter.string(
            celsius: snapshot.temperatureCelsius, unit: model.settings.temperatureUnit)
        return WeatherSentence.make(condition: snapshot.condition, temperature: temperature, place: model.locationName)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                WindowPreview(condition: model.liveSnapshot?.condition, isDay: model.liveSnapshot?.isDay ?? true)
                    .frame(height: 132)
                Text(weatherLine ?? "Choose where to look, and this window fills with today’s weather.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .contentTransition(.opacity)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: weatherLine)
            }

            Group {
                switch step {
                case .place: placeStep
                case .feel: feelStep
                }
            }
            .transition(
                reduceMotion
                    ? .opacity
                    : .asymmetric(
                        insertion: .move(edge: .trailing).combined(with: .opacity),
                        removal: .move(edge: .leading).combined(with: .opacity)))
        }
        .padding(24)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .background { FrostedPane() }
    }

    // MARK: Step 1

    private var placeStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Where’s your window?")
                    .font(.title.weight(.semibold))
                Text("Windowsill shows the weather outside, quietly, on your desktop. Choose where to look.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 8) {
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
                Spacer()
                Button("Not Now") { finish() }
                Button("Next") { go(to: .feel) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(chosenLocation == nil)
            }
        }
    }

    // MARK: Step 2

    private var feelStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("How much weather?")
                    .font(.title.weight(.semibold))
                Text("Watch your desktop as you choose. You can change this any time from the menu bar.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 10) {
                ForEach(Intensity.allCases) { intensity in
                    IntensityCard(
                        intensity: intensity, isSelected: model.settings.intensity == intensity
                    ) {
                        model.settings.intensity = intensity
                    }
                }
            }

            Divider()

            HStack {
                Toggle("Open Windowsill at login", isOn: $opensAtLogin)
                Spacer()
                Button("Back") { go(to: .place) }
                Button("Done") { finish() }
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private func go(to next: Step) {
        if reduceMotion {
            step = next
        } else {
            withAnimation(.spring(duration: 0.45, bounce: 0.12)) { step = next }
        }
    }

    private func finish() {
        if opensAtLogin { launchAtLogin.setEnabled(true) }
        model.finishWelcome()
    }
}

/// One of Subtle, Medium, Full: a little sample of density, the name, and what it's for.
private struct IntensityCard: View {
    let intensity: Intensity
    let isSelected: Bool
    let action: () -> Void

    private var flakes: Int {
        switch intensity {
        case .subtle: 7
        case .medium: 16
        case .full: 30
        }
    }

    private var caption: String {
        switch intensity {
        case .subtle: "Barely there. The default."
        case .medium: "Noticeable when you look."
        case .full: "The whole storm."
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Canvas { canvas, size in
                    for i in 0..<flakes {
                        let a = sin(Double(i) * 12.9898) * 43_758.5453
                        let b = sin(Double(i) * 78.233) * 12_345.6789
                        let x = (a - a.rounded(.down)) * size.width
                        let y = (b - b.rounded(.down)) * size.height
                        let r = 0.8 + 1.4 * (a - a.rounded(.down))
                        canvas.fill(
                            Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                            with: .color(.primary.opacity(0.55)))
                    }
                }
                .frame(height: 34)
                Text(intensity.displayName).font(.headline)
                Text(caption).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.04))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.accentColor : Color.primary.opacity(0.1), lineWidth: isSelected ? 1.5 : 0.5)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The panel's background: frosted glass the desktop's weather shows through, with frost
/// feathering in from the corners.
private struct FrostedPane: View {
    var body: some View {
        ZStack {
            VisualEffectBackground()
            FrostEdges(strength: 0.6)
        }
        .ignoresSafeArea()
    }
}

private struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
