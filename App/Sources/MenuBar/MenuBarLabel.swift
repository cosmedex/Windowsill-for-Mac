import SwiftUI

/// The status item: a condition symbol, optionally followed by the temperature.
struct MenuBarLabel: View {
    let model: AppModel

    var body: some View {
        // A single Text with an interpolated Image renders reliably in the menu bar,
        // where HStacks are flattened unpredictably.
        if let temperature = model.temperatureText {
            Text("\(Image(systemName: model.symbolName)) \(temperature)")
                .accessibilityLabel(accessibilityText)
        } else {
            Image(systemName: model.symbolName)
                .accessibilityLabel(accessibilityText)
        }
    }

    private var accessibilityText: String {
        var parts = ["Windowsill", model.condition?.displayName ?? "no weather yet"]
        if let temperature = model.temperatureText { parts.append(temperature) }
        if model.isPaused { parts.append("paused") }
        return parts.joined(separator: ", ")
    }
}
