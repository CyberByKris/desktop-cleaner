import SwiftUI
import AppKit

struct MainView: View {
    @EnvironmentObject private var appState: AppState
    @State private var showLogs = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Desktop Cleaner")
                .font(.title)

            if let last = appState.runViewModel.lastRunAt {
                Text("Last run: \(last.formatted(date: .abbreviated, time: .shortened))")
            } else {
                Text("Last run: never")
            }

            if let summary = appState.runViewModel.lastSummary {
                Text("Moved: \(summary.moved), Skipped: \(summary.skipped), Errors: \(summary.errors)")
                    .font(.subheadline)
            }

            HStack(spacing: 12) {
                Button("Run Now") {
                    Task { await appState.runViewModel.runNow() }
                }
                .disabled(appState.runViewModel.isRunning)

                Button("Open Settings") {
                    NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
                }

                Button("View Logs") {
                    showLogs = true
                }
            }

            RunProgressView(viewModel: appState.runViewModel)

            Spacer()
        }
        .padding(20)
        .frame(minWidth: 680, minHeight: 380)
        .sheet(isPresented: $showLogs) {
            LogView(logger: appState.logger)
        }
    }
}
