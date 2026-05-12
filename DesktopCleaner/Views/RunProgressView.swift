import SwiftUI

struct RunProgressView: View {
    @ObservedObject var viewModel: RunViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Progress")
                .font(.headline)

            ProgressView(value: progressValue)

            Text("Processed: \(viewModel.progress.processed)/\(viewModel.progress.total)")
            Text("Moved: \(viewModel.progress.moved)  Skipped: \(viewModel.progress.skipped)  Errors: \(viewModel.progress.errors)")
                .font(.subheadline)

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
}
