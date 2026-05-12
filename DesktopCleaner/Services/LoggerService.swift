import Foundation

protocol LoggerService {
    func startRun(trigger: RunTrigger, settings: AppSettings) -> UUID
    func logFileEvent(runId: UUID, event: FileEvent)
    func finishRun(runId: UUID, summary: RunSummary)
    func listLogFiles() -> [URL]
}

final class FileLoggerService: LoggerService {
    private let fm = FileManager.default
    private var openRuns: [UUID: URL] = [:]

    private var logsDir: URL {
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("DesktopCleaner/logs", isDirectory: true)
    }

    func startRun(trigger: RunTrigger, settings: AppSettings) -> UUID {
        let runId = UUID()
        do {
            try fm.createDirectory(at: logsDir, withIntermediateDirectories: true)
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
        let line = "file status=\(event.status) category=\(event.category?.rawValue ?? "none") src=\(event.sourcePath) dst=\(event.destinationPath ?? "") msg=\(event.message)"
        append(fileURL: fileURL, line: line)
    }

    func finishRun(runId: UUID, summary: RunSummary) {
        guard let fileURL = openRuns.removeValue(forKey: runId) else { return }
        append(fileURL: fileURL, line: "summary eligible=\(summary.totalEligible) moved=\(summary.moved) skipped=\(summary.skipped) errors=\(summary.errors)")
        append(fileURL: fileURL, line: "end time=\(isoStamp(Date()))")
    }

    func listLogFiles() -> [URL] {
        (try? fm.contentsOfDirectory(at: logsDir, includingPropertiesForKeys: [.creationDateKey], options: [.skipsHiddenFiles]))?
            .sorted { $0.lastPathComponent > $1.lastPathComponent } ?? []
    }

    private func append(fileURL: URL, line: String) {
        let data = (line + "\n").data(using: .utf8) ?? Data()
        if !fm.fileExists(atPath: fileURL.path) {
            try? data.write(to: fileURL, options: .atomic)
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
}
