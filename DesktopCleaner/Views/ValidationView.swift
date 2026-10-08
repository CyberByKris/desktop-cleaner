import SwiftUI

struct ValidationView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var viewModel: ValidationViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Validation Center")
                .font(.title3)

            HStack(spacing: 12) {
                Text("Failures: \(viewModel.failureCount)")
                Text("Warnings: \(viewModel.warningCount)")
                if let lastCheckedAt = viewModel.lastCheckedAt {
                    Text("Checked: \(lastCheckedAt.formatted(date: .abbreviated, time: .shortened))")
                }
            }
            .font(.subheadline)

            List(viewModel.checks) { check in
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(check.status.label) • \(check.title)")
                    Text(check.detail)
                        .font(.caption)
                }
            }

            HStack {
                Button("Refresh Checks") {
                    viewModel.refresh()
                }
                Button("Close") {
                    dismiss()
                }
                Spacer()
            }
        }
        .padding(16)
        .frame(minWidth: 840, minHeight: 480)
    }
}
