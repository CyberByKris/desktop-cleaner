import SwiftUI

struct LogView: View {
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
                Spacer()
            }
        }
        .padding(16)
        .frame(minWidth: 760, minHeight: 420)
        .onAppear { load() }
    }

    private func load() {
        let files = logger.listLogFiles()
        guard let latest = files.first,
              let text = try? String(contentsOf: latest) else {
            content = "No logs found."
            return
        }
        content = text
    }
}
