import SwiftUI

@main
struct DesktopCleanerApp: App {
    @StateObject private var appState: AppState
    @State private var didStartSelfTest = false

    init() {
        let arguments = CommandLine.arguments
        let isTestMode = arguments.contains("--self-test") || arguments.contains("--undo-test")

        if isTestMode {
            let workspace = URL(fileURLWithPath: "/private/tmp", isDirectory: true)
                .appendingPathComponent("DesktopCleaner-Isolated-Test-\(UUID().uuidString)", isDirectory: true)
            try? FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: false)
            _appState = StateObject(wrappedValue: AppState(testWorkspace: workspace))
        } else {
            _appState = StateObject(wrappedValue: AppState())
        }
    }

    var body: some Scene {
        WindowGroup {
            MainView()
                .environmentObject(appState)
                .task {
                    guard !didStartSelfTest else { return }
                    didStartSelfTest = true
                    if CommandLine.arguments.contains("--self-test") {
                        await appState.runSelfTestAndExit()
                    } else if CommandLine.arguments.contains("--undo-test") {
                        await appState.runUndoTestAndExit()
                    }
                }
        }
        Settings {
            SettingsView(viewModel: appState.settingsViewModel)
                .environmentObject(appState)
        }
    }
}
