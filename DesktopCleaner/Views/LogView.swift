import SwiftUI

struct LogView: View {
    @Environment(\.dismiss) private var dismiss
    let logger: FileLoggerService
    @State private var content = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Logs")
                .font(.title3)

            ScrollView {
                Text(content)
                    .font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack {
                Button("Refresh") { load() }
                Button("Close") { dismiss() }
                Spacer()
            }
        }
        .padding(16)
        .frame(minWidth: 760, minHeight: 420)
        .onAppear { load() }
    }

    private func load() {
        content = logger.latestLogPreview(maxBytes: 64 * 1024)
    }
}
