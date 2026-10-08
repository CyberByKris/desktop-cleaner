import XCTest
@testable import DesktopCleaner

final class TestModeIsolationTests: XCTestCase {
    func testSelfTestUsesOnlyDisposableWorkspace() throws {
        let workspace = try makeWorkspace()
        let outsideSentinel = workspace.deletingLastPathComponent()
            .appendingPathComponent("outside-\(UUID().uuidString).txt")
        let outsidePayload = Data("outside".utf8)
        try outsidePayload.write(to: outsideSentinel)
        addTeardownBlock { try? FileManager.default.removeItem(at: outsideSentinel) }

        let result = try IsolatedSafetyTestRunner.runSelfTest(in: workspace)

        XCTAssertEqual(result.moved, 0)
        XCTAssertEqual(result.simulated, 1)
        XCTAssertTrue(result.sourcePreserved)
        XCTAssertTrue(result.destinationAbsent)
        XCTAssertEqual(try Data(contentsOf: outsideSentinel), outsidePayload)
    }

    func testUndoTestUsesOnlyDisposableWorkspace() throws {
        let workspace = try makeWorkspace()
        let outsideSentinel = workspace.deletingLastPathComponent()
            .appendingPathComponent("outside-\(UUID().uuidString).txt")
        let outsidePayload = Data("outside".utf8)
        try outsidePayload.write(to: outsideSentinel)
        addTeardownBlock { try? FileManager.default.removeItem(at: outsideSentinel) }

        let result = try IsolatedSafetyTestRunner.runUndoTest(in: workspace)

        XCTAssertTrue(result.restored)
        XCTAssertTrue(result.destinationRemoved)
        XCTAssertTrue(result.contentVerified)
        XCTAssertEqual(try Data(contentsOf: outsideSentinel), outsidePayload)
    }

    private func makeWorkspace() throws -> URL {
        let workspace = URL(fileURLWithPath: "/private/tmp", isDirectory: true)
            .appendingPathComponent("DesktopCleaner-TestMode-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: false)
        addTeardownBlock { try? FileManager.default.removeItem(at: workspace) }
        return workspace
    }
}
