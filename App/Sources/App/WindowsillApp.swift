import SwiftUI
import WindowsillCore

@main
struct WindowsillApp: App {
    @State private var model = AppModel(settings: AppSettings())

    var body: some Scene {
        MenuBarExtra {
            MenuBarContent(model: model)
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.menu)
        // No SwiftUI `Settings` scene: SettingsWindowController owns that window.
    }
}
