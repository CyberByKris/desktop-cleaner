import XCTest
@testable import DesktopCleaner

final class CleanupSafetyTests: XCTestCase {
    private final class StubScanner: DesktopScanning {
        let files: [FileCandidate]

        init(files: [FileCandidate]) {
            self.files = files
        }

        func scanDesktop() throws -> [FileCandidate] {
            files
        }
    }

    func testDryRunReportsSimulatedWithoutMovingFiles() throws {
        let fixture = try makeCleanupFixture(fileNames: ["one.txt"], dryRun: true)

        let summary = fixture.cleanup.runBlocking(
            trigger: .manual,
            cancellationController: RunCancellationController(),
            progress: { _ in }
        )

        XCTAssertEqual(summary.mode, .dryRun)
        XCTAssertEqual(summary.moved, 0)
        XCTAssertEqual(summary.simulated, 1)
        XCTAssertEqual(summary.errors, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: fixture.sources[0].path))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: fixture.destination.path), [])
    }

    func testCancellationStopsBeforeSecondSimulatedOperation() throws {
        let fixture = try makeCleanupFixture(fileNames: ["one.txt", "two.txt"], dryRun: true)
        let controller = RunCancellationController()

        let summary = fixture.cleanup.runBlocking(
            trigger: .manual,
            cancellationController: controller,
            progress: { update in
                if update.processed == 1 {
                    controller.cancel()
                }
            }
        )

        XCTAssertTrue(summary.wasCancelled)
        XCTAssertEqual(summary.moved, 0)
        XCTAssertEqual(summary.simulated, 1)
        XCTAssertTrue(fixture.sources.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: fixture.destination.path), [])
    }

    private func makeCleanupFixture(
        fileNames: [String],
        dryRun: Bool
    ) throws -> (cleanup: CleanupService, sources: [URL], destination: URL) {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("DesktopCleaner-CleanupTests-\(UUID().uuidString)", isDirectory: true)
        let sourceDirectory = root.appendingPathComponent("source", isDirectory: true)
        let destination = root.appendingPathComponent("destination", isDirectory: true)
        try fm.createDirectory(at: sourceDirectory, withIntermediateDirectories: true)
        try fm.createDirectory(at: destination, withIntermediateDirectories: true)
        addTeardownBlock { try? fm.removeItem(at: root) }

        let sources = try fileNames.map { name -> URL in
            let url = sourceDirectory.appendingPathComponent(name)
            try Data(name.utf8).write(to: url)
            return url
        }
        let candidates = sources.map {
            FileCandidate(
                url: $0,
                name: $0.lastPathComponent,
                ext: $0.pathExtension,
                modifiedAt: Date(timeIntervalSinceNow: -60),
                isHidden: false,
                isDirectory: false,
                isSymlink: false,
                isLocked: false
            )
        }

        var settings = AppSettings.default
        settings.dryRunEnabled = dryRun
        settings.benchmarkModeEnabled = false
        var documents = settings.category(.documents) ?? CategorySettings(type: .documents, enabled: true, destinationPath: "", daysOld: 0)
        documents.enabled = true
        documents.destinationPath = destination.path
        documents.daysOld = 0
        settings.update(documents)

        let cleanup = CleanupService(
            settingsStore: InMemorySettingsStore(settings: settings),
            scanner: StubScanner(files: candidates),
            classifier: FileClassifier(),
            pathBuilder: PathBuilder(),
            moveExecutor: MoveExecutor(),
            rollbackManager: RollbackManager(rootDirectory: root.appendingPathComponent("rollback", isDirectory: true)),
            logger: FileLoggerService(logsDirectory: root.appendingPathComponent("logs", isDirectory: true)),
            systemConditionMonitor: SystemConditionMonitor()
        )
        return (cleanup, sources, destination)
    }
}
