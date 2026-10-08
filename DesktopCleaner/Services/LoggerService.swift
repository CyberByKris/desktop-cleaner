import Foundation

protocol LoggerService {
    func startRun(trigger: RunTrigger, settings: AppSettings) -> UUID
    func logFileEvent(runId: UUID, event: FileEvent)
    func logMessage(runId: UUID, message: String)
    func finishRun(runId: UUID, summary: RunSummary)
    func listLogFiles() -> [URL]
    func latestLogPreview(maxBytes: Int) -> String
    func runHistory() -> [RunHistoryEntry]
}

final class FileLoggerService: LoggerService {
    private let fm = FileManager.default
    private var openRuns: [UUID: URL] = [:]
    private let logsDir: URL

    init(logsDirectory: URL? = nil) {
        if let logsDirectory {
            self.logsDir = logsDirectory.standardizedFileURL
        } else {
            let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            self.logsDir = base.appendingPathComponent("DesktopCleaner/logs", isDirectory: true)
        }
    }

    func startRun(trigger: RunTrigger, settings: AppSettings) -> UUID {
        let runId = UUID()
        do {
            try fm.createDirectory(
                at: logsDir,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: logsDir.path)
            let fileURL = logsDir.appendingPathComponent("run-\(isoStamp(Date()))-\(runId.uuidString).log")
            openRuns[runId] = fileURL
            append(fileURL: fileURL, line: "start trigger=\(trigger.rawValue) time=\(isoStamp(Date()))")
            append(fileURL: fileURL, line: "settings run=\(settings.runHour):\(String(format: "%02d", settings.runMinute))")
            rotateLogs()
        } catch {
            // Best-effort logger.
        }
        return runId
    }

    func logFileEvent(runId: UUID, event: FileEvent) {
        guard let fileURL = openRuns[runId] else { return }
        let line = "file status=\(event.status) category=\(event.category?.rawValue ?? "none") msg=\(sanitized(event.message))"
        append(fileURL: fileURL, line: line)
    }

    func logMessage(runId: UUID, message: String) {
        guard let fileURL = openRuns[runId] else { return }
        append(fileURL: fileURL, line: "debug \(sanitized(message))")
    }

    func finishRun(runId: UUID, summary: RunSummary) {
        guard let fileURL = openRuns.removeValue(forKey: runId) else { return }
        append(fileURL: fileURL, line: "summary mode=\(summary.mode.rawValue) eligible=\(summary.totalEligible) moved=\(summary.moved) simulated=\(summary.simulated) skipped=\(summary.skipped) errors=\(summary.errors) peakMemoryMB=\(summary.peakResidentMemoryMB) cancelled=\(summary.wasCancelled) durationSeconds=\(String(format: "%.2f", summary.durationSeconds))")
        append(fileURL: fileURL, line: "end time=\(isoStamp(Date()))")
    }

    func listLogFiles() -> [URL] {
        (try? fm.contentsOfDirectory(at: logsDir, includingPropertiesForKeys: [.creationDateKey], options: [.skipsHiddenFiles]))?
            .sorted { $0.lastPathComponent > $1.lastPathComponent } ?? []
    }

    func latestLogPreview(maxBytes: Int = 64 * 1024) -> String {
        guard let latest = listLogFiles().first,
              let handle = try? FileHandle(forReadingFrom: latest) else {
            return "No logs found."
        }

        defer { try? handle.close() }

        do {
            let attributes = try fm.attributesOfItem(atPath: latest.path)
            let fileSize = (attributes[.size] as? NSNumber)?.intValue ?? 0
            let bytesToRead = max(0, min(fileSize, maxBytes))

            if fileSize > bytesToRead {
                try handle.seek(toOffset: UInt64(fileSize - bytesToRead))
            }

            let data = try handle.readToEnd() ?? Data()
            let text = String(decoding: data, as: UTF8.self)

            if fileSize > bytesToRead, let newlineIndex = text.firstIndex(of: "\n") {
                return String(text[text.index(after: newlineIndex)...])
            }

            return text.isEmpty ? "No logs found." : text
        } catch {
            return "Failed to read logs: \(error.localizedDescription)"
        }
    }

    func runHistory() -> [RunHistoryEntry] {
        listLogFiles().compactMap(parseHistoryEntry)
    }

    private func append(fileURL: URL, line: String) {
        let data = (line + "\n").data(using: .utf8) ?? Data()
        if !fm.fileExists(atPath: fileURL.path) {
            do {
                try data.write(to: fileURL, options: .atomic)
                try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
            } catch {
                // Best-effort logger.
            }
            return
        }
        guard let handle = try? FileHandle(forWritingTo: fileURL) else { return }
        defer { try? handle.close() }
        do {
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
        } catch {
            // Best-effort logger.
        }
    }

    private func rotateLogs() {
        let files = listLogFiles()
        guard files.count > 30 else { return }
        for file in files.dropFirst(30) {
            try? fm.removeItem(at: file)
        }
    }

    private func isoStamp(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }

    private func parseHistoryEntry(logURL: URL) -> RunHistoryEntry? {
        guard let text = try? String(contentsOf: logURL) else { return nil }
        let lines = text.split(separator: "\n").map(String.init)

        guard let startLine = lines.first(where: { $0.hasPrefix("start ") }),
              let summaryLine = lines.first(where: { $0.hasPrefix("summary ") }) else {
            return nil
        }

        let startTokens = tokenMap(from: startLine)
        let summaryTokens = tokenMap(from: summaryLine)

        guard let timeString = startTokens["time"],
              let startedAt = ISO8601DateFormatter().date(from: timeString),
              let triggerRaw = startTokens["trigger"],
              let trigger = RunTrigger(rawValue: triggerRaw),
              let modeRaw = summaryTokens["mode"],
              let mode = RunExecutionMode(rawValue: modeRaw),
              let eligible = intValue(summaryTokens["eligible"]),
              let moved = intValue(summaryTokens["moved"]),
              let simulated = intValue(summaryTokens["simulated"] ?? "0"),
              let skipped = intValue(summaryTokens["skipped"]),
              let errors = intValue(summaryTokens["errors"]),
              let peakMemoryMB = intValue(summaryTokens["peakMemoryMB"]),
              let cancelled = boolValue(summaryTokens["cancelled"]),
              let durationSeconds = doubleValue(summaryTokens["durationSeconds"]) else {
            return nil
        }

        let summary = RunSummary(
            moved: moved,
            simulated: simulated,
            skipped: skipped,
            errors: errors,
            totalEligible: eligible,
            peakResidentMemoryMB: peakMemoryMB,
            wasCancelled: cancelled,
            mode: mode,
            durationSeconds: durationSeconds
        )

        return RunHistoryEntry(
            id: logURL.lastPathComponent,
            startedAt: startedAt,
            trigger: trigger,
            summary: summary,
            logURL: logURL
        )
    }

    private func tokenMap(from line: String) -> [String: String] {
        let payload = line.split(separator: " ").dropFirst()
        var tokens: [String: String] = [:]

        for token in payload {
            let parts = token.split(separator: "=", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            tokens[parts[0]] = parts[1]
        }

        return tokens
    }

    private func intValue(_ value: String?) -> Int? {
        guard let value else { return nil }
        return Int(value)
    }

    private func boolValue(_ value: String?) -> Bool? {
        guard let value else { return nil }
        return Bool(value)
    }

    private func doubleValue(_ value: String?) -> Double? {
        guard let value else { return nil }
        return Double(value)
    }

    private func sanitized(_ message: String) -> String {
        let lowercase = message.lowercased()
        let sensitiveTerms = ["password", "credential", "secret", "access_token", "api_key", "private_key"]
        if sensitiveTerms.contains(where: lowercase.contains) {
            return "[sensitive detail omitted]"
        }
        if message.contains("/") || message.contains("file://") {
            return "[path detail omitted]"
        }
        return message.replacingOccurrences(of: "\n", with: " ")
    }
}
