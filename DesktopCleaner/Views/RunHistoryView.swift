import SwiftUI

struct RunHistoryView: View {
    @Environment(\.dismiss) private var dismiss
    let logger: FileLoggerService
    @State private var entries: [RunHistoryEntry] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Run History")
                .font(.title3)

            List(entries) { entry in
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(entry.summary.mode.displayName) • \(entry.trigger.rawValue.capitalized)")
                    Text(
                        "\(entry.startedAt.formatted(date: .abbreviated, time: .shortened)) • moved \(entry.summary.moved) • simulated \(entry.summary.simulated) • skipped \(entry.summary.skipped) • errors \(entry.summary.errors) • peak RAM \(entry.summary.peakResidentMemoryMB) MB"
                    )
                    .font(.caption)
                }
            }

            HStack {
                Button("Refresh") {
                    load()
                }
                Button("Close") {
                    dismiss()
                }
                Spacer()
            }
        }
        .padding(16)
        .frame(minWidth: 860, minHeight: 460)
        .onAppear {
            load()
        }
    }

    private func load() {
        entries = logger.runHistory()
    }
}
