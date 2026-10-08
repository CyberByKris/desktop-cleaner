import SwiftUI

struct RollbackView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var viewModel: RollbackViewModel
    @State private var confirmUndo = false

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Rollback Vault")
                    .font(.title3)

                List(selection: $viewModel.selectedEntryID) {
                    ForEach(viewModel.entries) { entry in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(entry.fileName)
                            Text("\(entry.category) • \(entry.archivedAt.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption)
                        }
                        .tag(entry.id)
                    }
                }
            }
            .frame(minWidth: 320)

            VStack(alignment: .leading, spacing: 10) {
                if let entry = viewModel.selectedEntry {
                    Text("Original Folder")
                        .font(.headline)
                    Text(entry.sourceURL.deletingLastPathComponent().lastPathComponent)
                        .font(.caption)

                    Text("Destination Folder")
                        .font(.headline)
                    Text(entry.destinationURL.deletingLastPathComponent().lastPathComponent)
                        .font(.caption)

                    Text("Recovery Verification")
                        .font(.headline)
                    Text(entry.isVerifiedForUndo ? "SHA-256 and file identity available" : "Legacy record — automatic undo unavailable")
                        .font(.caption)
                } else {
                    Text("Select a rollback entry to inspect or restore.")
                }

                if let statusMessage = viewModel.statusMessage {
                    Text(statusMessage)
                        .font(.caption)
                }

                if let errorMessage = viewModel.errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                HStack {
                    Button("Refresh") {
                        viewModel.load()
                    }

                    Button("Restore Copy") {
                        viewModel.restoreSelected()
                    }
                    .disabled(viewModel.selectedEntry == nil)

                    Button("Undo Move") {
                        confirmUndo = true
                    }
                    .disabled(viewModel.selectedEntry?.isVerifiedForUndo != true)

                    Button("Close") {
                        dismiss()
                    }
                }

                Spacer()
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .padding(16)
        .frame(minWidth: 900, minHeight: 460)
        .confirmationDialog(
            "Undo this verified move?",
            isPresented: $confirmUndo,
            titleVisibility: .visible
        ) {
            Button("Undo Verified Move", role: .destructive) {
                viewModel.undoSelectedMove()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Desktop Cleaner will restore the archived source, revalidate the organized copy, and remove it only if its SHA-256 and file identity are unchanged.")
        }
    }
}
