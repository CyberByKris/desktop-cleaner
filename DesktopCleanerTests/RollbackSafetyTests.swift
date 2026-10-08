import XCTest
@testable import DesktopCleaner

final class RollbackSafetyTests: XCTestCase {
    private struct Fixture {
        let root: URL
        let manager: RollbackManager
        let source: URL
        let destination: URL
        let entry: RollbackEntry
        let payload: Data
    }

    func testModifiedDestinationRefusesUndo() throws {
        let fixture = try makeFixture(payload: Data("original-content".utf8))
        try Data("modified-destination".utf8).write(to: fixture.destination)

        XCTAssertThrowsError(try fixture.manager.undoMove(entry: fixture.entry))
        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.source.path))
        XCTAssertEqual(try Data(contentsOf: fixture.destination), Data("modified-destination".utf8))
        XCTAssertTrue(FileManager.default.fileExists(atPath: fixture.entry.archiveURL.path))
    }

    func testReplacedDestinationWithSameContentRefusesUndo() throws {
        let fixture = try makeFixture(payload: Data("same-content".utf8))
        try FileManager.default.removeItem(at: fixture.destination)
        try fixture.payload.write(to: fixture.destination)

        XCTAssertThrowsError(try fixture.manager.undoMove(entry: fixture.entry))
        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.source.path))
        XCTAssertEqual(try Data(contentsOf: fixture.destination), fixture.payload)
    }

    func testMissingDestinationRestoresSourceWithoutDeletingAnythingElse() throws {
        let fixture = try makeFixture(payload: Data("recover-me".utf8))
        try FileManager.default.removeItem(at: fixture.destination)

        let result = try fixture.manager.undoMove(entry: fixture.entry)

        XCTAssertTrue(result.destinationWasMissing)
        XCTAssertFalse(result.removedDestination)
        XCTAssertTrue(result.rollbackCleanedUp)
        XCTAssertEqual(try Data(contentsOf: fixture.source), fixture.payload)
        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.destination.path))
    }

    func testExistingSourceCollisionRefusesUndo() throws {
        let fixture = try makeFixture(payload: Data("archived".utf8))
        let collision = Data("new-user-file".utf8)
        try collision.write(to: fixture.source)

        XCTAssertThrowsError(try fixture.manager.undoMove(entry: fixture.entry))
        XCTAssertEqual(try Data(contentsOf: fixture.source), collision)
        XCTAssertEqual(try Data(contentsOf: fixture.destination), fixture.payload)
        XCTAssertTrue(FileManager.default.fileExists(atPath: fixture.entry.archiveURL.path))
    }

    func testSameSizeDifferentContentRefusesUndo() throws {
        let fixture = try makeFixture(payload: Data("AAAA".utf8))
        try Data("BBBB".utf8).write(to: fixture.destination)

        XCTAssertThrowsError(try fixture.manager.undoMove(entry: fixture.entry))
        XCTAssertEqual(try Data(contentsOf: fixture.destination), Data("BBBB".utf8))
        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.source.path))
    }

    func testInterruptedProtectedMovePreservesSourceAndVerifiedCopies() throws {
        let root = try makeTemporaryRoot()
        let sourceDirectory = root.appendingPathComponent("source", isDirectory: true)
        let destinationDirectory = root.appendingPathComponent("destination", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)

        let payload = Data("preserve-on-interruption".utf8)
        let source = sourceDirectory.appendingPathComponent("fixture.txt")
        let destination = destinationDirectory.appendingPathComponent("fixture.txt")
        try payload.write(to: source)

        let manager = RollbackManager(
            rootDirectory: root.appendingPathComponent("rollback", isDirectory: true),
            failureInjector: { point in
                if point == .beforeSourceRemoval {
                    throw FileIntegrity.safetyError("injected interruption")
                }
            }
        )

        XCTAssertThrowsError(
            try manager.protectedMove(
                source: source,
                finalDestination: destination,
                runId: UUID(),
                category: .other
            )
        )
        XCTAssertEqual(try Data(contentsOf: source), payload)
        XCTAssertEqual(try Data(contentsOf: destination), payload)
        XCTAssertEqual(manager.listEntries().first?.operationState, .prepared)
    }

    func testSuccessfulUndoVerifiesAndRemovesOnlyOriginalDestination() throws {
        let fixture = try makeFixture(payload: Data("verified-undo".utf8))

        let result = try fixture.manager.undoMove(entry: fixture.entry)

        XCTAssertTrue(result.removedDestination)
        XCTAssertFalse(result.destinationWasMissing)
        XCTAssertTrue(result.rollbackCleanedUp)
        XCTAssertNil(result.warning)
        XCTAssertEqual(try Data(contentsOf: fixture.source), fixture.payload)
        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.destination.path))
    }

    func testSymlinkSourceIsRefusedWithoutChangingTarget() throws {
        let root = try makeTemporaryRoot()
        let realSource = root.appendingPathComponent("real.txt")
        let linkedSource = root.appendingPathComponent("linked.txt")
        let destination = root.appendingPathComponent("destination.txt")
        let payload = Data("do-not-follow".utf8)
        try payload.write(to: realSource)
        try FileManager.default.createSymbolicLink(at: linkedSource, withDestinationURL: realSource)

        let manager = RollbackManager(rootDirectory: root.appendingPathComponent("rollback", isDirectory: true))
        XCTAssertThrowsError(
            try manager.protectedMove(
                source: linkedSource,
                finalDestination: destination,
                runId: UUID(),
                category: .other
            )
        )
        XCTAssertEqual(try Data(contentsOf: realSource), payload)
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))
    }

    func testSymlinkDestinationDirectoryIsRefused() throws {
        let root = try makeTemporaryRoot()
        let source = root.appendingPathComponent("source.txt")
        let realDirectory = root.appendingPathComponent("real-destination", isDirectory: true)
        let linkedDirectory = root.appendingPathComponent("linked-destination", isDirectory: true)
        try Data("preserve-source".utf8).write(to: source)
        try FileManager.default.createDirectory(at: realDirectory, withIntermediateDirectories: false)
        try FileManager.default.createSymbolicLink(at: linkedDirectory, withDestinationURL: realDirectory)

        let manager = RollbackManager(rootDirectory: root.appendingPathComponent("rollback", isDirectory: true))
        XCTAssertThrowsError(
            try manager.protectedMove(
                source: source,
                finalDestination: linkedDirectory.appendingPathComponent("source.txt"),
                runId: UUID(),
                category: .other
            )
        )
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: realDirectory.path), [])
    }

    private func makeFixture(payload: Data) throws -> Fixture {
        let root = try makeTemporaryRoot()
        let sourceDirectory = root.appendingPathComponent("source", isDirectory: true)
        let destinationDirectory = root.appendingPathComponent("destination", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)

        let source = sourceDirectory.appendingPathComponent("fixture.txt")
        let destination = destinationDirectory.appendingPathComponent("fixture.txt")
        try payload.write(to: source)

        let manager = RollbackManager(rootDirectory: root.appendingPathComponent("rollback", isDirectory: true))
        _ = try manager.protectedMove(
            source: source,
            finalDestination: destination,
            runId: UUID(),
            category: .other
        )
        let entry = try XCTUnwrap(manager.listEntries().first)
        return Fixture(root: root, manager: manager, source: source, destination: destination, entry: entry, payload: payload)
    }

    private func makeTemporaryRoot() throws -> URL {
        let root = URL(fileURLWithPath: "/private/tmp", isDirectory: true)
            .appendingPathComponent("DesktopCleaner-RollbackTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return root
    }
}
