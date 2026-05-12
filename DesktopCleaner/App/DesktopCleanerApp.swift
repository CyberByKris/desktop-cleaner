import SwiftUI

@main
struct DesktopCleanerApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            MainView()
                .environmentObject(appState)
        }
        Settings {
            SettingsView(viewModel: appState.settingsViewModel)
                .environmentObject(appState)
        }
    }
}
