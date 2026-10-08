import SwiftUI

struct RunProgressView: View {
    @ObservedObject var viewModel: RunViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Progress")
                .font(.headline)

            if viewModel.isRunning && viewModel.progress.total == 0 {
                ProgressView()
            } else if showEmptyRunState {
                ProgressView(value: 1)
            } else {
                ProgressView(value: progressValue)
            }

            Text("Mode: \(viewModel.progress.mode.displayName)")
                .font(.subheadline)
            Text("Processed: \(viewModel.progress.processed)/\(viewModel.progress.total)")
            Text("Moved: \(viewModel.progress.moved)  Simulated: \(viewModel.progress.simulated)  Skipped: \(viewModel.progress.skipped)  Errors: \(viewModel.progress.errors)")
                .font(.subheadline)
            Text("Resident Memory: \(viewModel.progress.residentMemoryMB) MB")
                .font(.subheadline)
            if showEmptyRunState {
                Text("No eligible desktop files matched your rules, so the run finished without moving anything.")
                    .font(.subheadline)
            }
            if viewModel.isRunning && viewModel.progress.total == 0 && !viewModel.progress.currentFile.isEmpty {
                Text(viewModel.progress.currentFile)
                    .font(.subheadline)
            }
            if viewModel.progress.isCancelling {
                Text("Cancelling after the current file operation finishes...")
                    .font(.subheadline)
            }

            if !viewModel.progress.currentFile.isEmpty {
                Text("Current: \(viewModel.progress.currentFile)")
                    .lineLimit(1)
            }
        }
    }

    private var progressValue: Double {
        guard viewModel.progress.total > 0 else { return 0 }
        return Double(viewModel.progress.processed) / Double(viewModel.progress.total)
    }

    private var showEmptyRunState: Bool {
        guard let summary = viewModel.lastSummary else { return false }
        return !viewModel.isRunning && !summary.wasCancelled && summary.errors == 0 && summary.totalEligible == 0
    }
}
