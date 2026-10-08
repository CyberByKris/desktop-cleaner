import Foundation

struct IsolatedSelfTestResult {
    let moved: Int
    let simulated: Int
    let sourcePreserved: Bool
    let destinationAbsent: Bool
}

struct IsolatedUndoTestResult {
    let restored: Bool
    let destinationRemoved: Bool
    let contentVerified: Bool
}

enum IsolatedSafetyTestRunner {
    static func runSelfTest(in workspace: URL) throws -> IsolatedSelfTestResult {
        let fm = FileManager.default
        let caseRoot = try makeCaseDirectory(named: "self-test", in: workspace, fileManager: fm)
        defer { try? fm.removeItem(at: caseRoot) }

        let desktop = caseRoot.appendingPathComponent("Desktop", isDirectory: true)
        let destinationRoot = caseRoot.appendingPathComponent("Destination", isDirectory: true)
        try fm.createDirectory(at: desktop, withIntermediateDirectories: true)
        try fm.createDirectory(at: destinationRoot, withIntermediateDirectories: true)

        let source = desktop.appendingPathComponent("isolated-fixture.txt")
        try Data("desktop-cleaner-isolated-self-test".utf8).write(to: source, options: .atomic)

        var settings = AppSettings.default
        settings.dryRunEnabled = true
        settings.benchmarkModeEnabled = false
        var documents = settings.category(.documents) ?? CategorySettings(type: .documents, enabled: true, destinationPath: "", daysOld: 0)
        documents.enabled = true
        documents.destinationPath = destinationRoot.path
        documents.daysOld = 0
        settings.update(documents)

        let cleanup = CleanupService(
            settingsStore: InMemorySettingsStore(settings: settings),
            scanner: DesktopScanner(desktopDirectory: desktop),
            classifier: FileClassifier(),
            pathBuilder: PathBuilder(),
            moveExecutor: MoveExecutor(),
            rollbackManager: RollbackManager(rootDirectory: caseRoot.appendingPathComponent("rollback", isDirectory: true)),
            logger: FileLoggerService(logsDirectory: caseRoot.appendingPathComponent("logs", isDirectory: true)),
            systemConditionMonitor: SystemConditionMonitor()
        )

        let summary = cleanup.runBlocking(
            trigger: .manual,
            cancellationController: RunCancellationController(),
            progress: { _ in }
        )
        let plannedDirectory = PathBuilder().destinationDirectory(root: destinationRoot, category: .documents, date: Date())
        let plannedDestination = plannedDirectory.appendingPathComponent(source.lastPathComponent)
        let sourcePreserved = fm.fileExists(atPath: source.path)
        let destinationAbsent = !fm.fileExists(atPath: plannedDestination.path)

        guard summary.mode == .dryRun,
              summary.moved == 0,
              summary.simulated == 1,
              sourcePreserved,
              destinationAbsent else {
            throw FileIntegrity.safetyError("Isolated self-test did not remain non-destructive")
        }

        return IsolatedSelfTestResult(
            moved: summary.moved,
            simulated: summary.simulated,
            sourcePreserved: sourcePreserved,
            destinationAbsent: destinationAbsent
        )
    }

    static func runUndoTest(in workspace: URL) throws -> IsolatedUndoTestResult {
        let fm = FileManager.default
        let caseRoot = try makeCaseDirectory(named: "undo-test", in: workspace, fileManager: fm)
        defer { try? fm.removeItem(at: caseRoot) }

        let sourceDirectory = caseRoot.appendingPathComponent("Source", isDirectory: true)
        let destinationDirectory = caseRoot.appendingPathComponent("Destination", isDirectory: true)
        try fm.createDirectory(at: sourceDirectory, withIntermediateDirectories: true)
        try fm.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)

        let payload = Data("desktop-cleaner-isolated-undo-test".utf8)
        let source = sourceDirectory.appendingPathComponent("isolated-fixture.txt")
        let destination = destinationDirectory.appendingPathComponent(source.lastPathComponent)
        try payload.write(to: source, options: .atomic)

        let manager = RollbackManager(rootDirectory: caseRoot.appendingPathComponent("rollback", isDirectory: true))
        _ = try manager.protectedMove(
            source: source,
            finalDestination: destination,
            runId: UUID(),
            category: .other
        )
        guard let entry = manager.listEntries().first else {
            throw FileIntegrity.safetyError("Isolated undo test could not create a rollback record")
        }

        _ = try manager.undoMove(entry: entry)
        let restoredData = try Data(contentsOf: source)
        let restored = fm.fileExists(atPath: source.path)
        let destinationRemoved = !fm.fileExists(atPath: destination.path)
        let contentVerified = restoredData == payload

        guard restored, destinationRemoved, contentVerified else {
            throw FileIntegrity.safetyError("Isolated undo verification failed")
        }

        return IsolatedUndoTestResult(
            restored: restored,
            destinationRemoved: destinationRemoved,
            contentVerified: contentVerified
        )
    }

    private static func makeCaseDirectory(
        named name: String,
        in workspace: URL,
        fileManager: FileManager
    ) throws -> URL {
        let temporaryRoot = URL(fileURLWithPath: "/private/tmp", isDirectory: true)
        guard workspace.path.hasPrefix(temporaryRoot.path + "/"),
              !workspace.pathComponents.contains(".."),
              !workspace.pathComponents.contains(".") else {
            throw FileIntegrity.safetyError("Test workspace must be inside the system temporary directory")
        }

        try fileManager.createDirectory(at: workspace, withIntermediateDirectories: true)
        let caseRoot = workspace.appendingPathComponent("\(name)-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: caseRoot, withIntermediateDirectories: false)
        return caseRoot
    }
}
