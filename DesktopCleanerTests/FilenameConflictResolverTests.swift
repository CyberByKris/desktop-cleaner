import XCTest
@testable import DesktopCleaner

final class FilenameConflictResolverTests: XCTestCase {
    func testMoveExecutorCanMoveWithoutConflict() throws {
        let fm = FileManager.default
        let temp = URL(fileURLWithPath: "/private/tmp", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let sourceDir = temp.appendingPathComponent("source", isDirectory: true)
        let destDir = temp.appendingPathComponent("dest", isDirectory: true)

        try fm.createDirectory(at: sourceDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: destDir, withIntermediateDirectories: true)

        let source = sourceDir.appendingPathComponent("a.txt")
        guard let data = "hello".data(using: .utf8) else {
            XCTFail("Failed to encode test payload")
            return
        }
        try data.write(to: source)

        let moved = try MoveExecutor().move(source: source, toDirectory: destDir)
        XCTAssertTrue(fm.fileExists(atPath: moved.path))
        XCTAssertFalse(fm.fileExists(atPath: source.path))

        try? fm.removeItem(at: temp)
    }
}
