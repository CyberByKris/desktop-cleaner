import XCTest
@testable import DesktopCleaner

final class LoggingPrivacyTests: XCTestCase {
    func testFileEventOmitsPathsAndSensitiveMessageDetails() throws {
        let root = URL(fileURLWithPath: "/private/tmp", isDirectory: true)
            .appendingPathComponent("DesktopCleaner-LoggingTests-\(UUID().uuidString)", isDirectory: true)
        let logs = root.appendingPathComponent("logs", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }

        let logger = FileLoggerService(logsDirectory: logs)
        let runID = logger.startRun(trigger: .manual, settings: .default)
        logger.logFileEvent(
            runId: runID,
            event: FileEvent(
                timestamp: Date(),
                sourcePath: "/Users/example/Desktop/private.txt",
                destinationPath: "/Volumes/private/archive/private.txt",
                category: .documents,
                status: "error",
                message: "credential value omitted by policy"
            )
        )
        logger.finishRun(
            runId: runID,
            summary: RunSummary(
                moved: 0,
                simulated: 0,
                skipped: 0,
                errors: 1,
                totalEligible: 1,
                peakResidentMemoryMB: 1,
                wasCancelled: false,
                mode: .live,
                durationSeconds: 0
            )
        )

        let preview = logger.latestLogPreview(maxBytes: 64 * 1024)
        XCTAssertFalse(preview.contains("/Users/example"))
        XCTAssertFalse(preview.contains("/Volumes/private"))
        XCTAssertFalse(preview.contains("private.txt"))
        XCTAssertFalse(preview.contains("credential value"))
        XCTAssertTrue(preview.contains("[sensitive detail omitted]"))

        let logURL = try XCTUnwrap(logger.listLogFiles().first)
        let attributes = try FileManager.default.attributesOfItem(atPath: logURL.path)
        XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o600)
    }
}
