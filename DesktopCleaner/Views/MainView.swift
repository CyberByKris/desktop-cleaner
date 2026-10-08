import SwiftUI
import AppKit

private enum DashboardSheet: String, Identifiable {
    case settings
    case logs
    case history
    case rollback
    case validation

    var id: String { rawValue }
}

struct MainView: View {
    @EnvironmentObject private var appState: AppState
    @State private var activeSheet: DashboardSheet?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Desktop Cleaner")
                .font(.title)

            if let last = appState.runViewModel.lastRunAt {
                Text("Last run: \(last.formatted(date: .abbreviated, time: .shortened))")
            } else {
                Text("Last run: never")
            }

            if let schedulerMessage = appState.runViewModel.schedulerMessage {
                Text(schedulerMessage)
                    .font(.subheadline)
            }

            if let summary = appState.runViewModel.lastSummary {
                Text("\(summary.wasCancelled ? "Cancelled" : "Completed") • Mode: \(summary.mode.displayName) • Moved: \(summary.moved), Simulated: \(summary.simulated), Skipped: \(summary.skipped), Errors: \(summary.errors), Peak RAM: \(summary.peakResidentMemoryMB) MB")
                    .font(.subheadline)
            }

            if let liveBlockMessage {
                Text(liveBlockMessage)
                    .font(.subheadline)
            }

            HStack(spacing: 12) {
                Button("Run Now") {
                    appState.runViewModel.startManualRun()
                }
                .disabled(appState.runViewModel.isRunning || isLiveRunBlocked)

                Button(appState.runViewModel.progress.isCancelling ? "Cancelling..." : "Cancel Run") {
                    appState.runViewModel.cancelRun()
                }
                .disabled(!appState.runViewModel.isRunning || appState.runViewModel.progress.isCancelling)

                Button("Open Settings") {
                    activeSheet = .settings
                }

                Button("Open Destination") {
                    openDestinationFolder()
                }
                .disabled(destinationFolderURL == nil)

                Button("View Logs") {
                    activeSheet = .logs
                }

                Button("Run History") {
                    activeSheet = .history
                }

                Button("Rollback Vault") {
                    appState.rollbackViewModel.load()
                    activeSheet = .rollback
                }

                Button("Validate Setup") {
                    appState.validationViewModel.refresh()
                    activeSheet = .validation
                }
            }

            if let destinationFolderURL {
                Text("Destination: \(destinationFolderURL.path)")
                    .font(.subheadline)
                    .lineLimit(1)
            }

            RunProgressView(viewModel: appState.runViewModel)

            Spacer()
        }
        .padding(20)
        .frame(minWidth: 680, minHeight: 380)
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .settings:
                SettingsView(viewModel: appState.settingsViewModel)
            case .logs:
                LogView(logger: appState.logger)
            case .history:
                RunHistoryView(logger: appState.logger)
            case .rollback:
                RollbackView(viewModel: appState.rollbackViewModel)
            case .validation:
                ValidationView(viewModel: appState.validationViewModel)
            }
        }
        .onAppear {
            appState.validationViewModel.refresh()
        }
    }

    private var currentSettings: AppSettings {
        appState.settingsViewModel.settings
    }

    private var isLiveRunBlocked: Bool {
        appState.validationViewModel.blockingFailureCount(for: currentSettings) > 0
    }

    private var liveBlockMessage: String? {
        appState.validationViewModel.liveRunBlockingMessage(for: currentSettings)
    }

    private var destinationFolderURL: URL? {
        let enabledDestinations = currentSettings.categories
            .filter(\.enabled)
            .map(\.destinationPath)
            .filter { !$0.isEmpty }

        guard let firstPath = enabledDestinations.first else { return nil }
        return URL(fileURLWithPath: firstPath, isDirectory: true)
    }

    private func openDestinationFolder() {
        guard let destinationFolderURL else { return }
        NSWorkspace.shared.open(destinationFolderURL)
    }
}
