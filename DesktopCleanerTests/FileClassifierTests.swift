import XCTest
@testable import DesktopCleaner

final class FileClassifierTests: XCTestCase {
    private let classifier = FileClassifier()

    func testScreenshotByNameAndExtension() {
        let file = FileCandidate(
            url: URL(fileURLWithPath: "/tmp/Screenshot 2026-02-23 at 1.22.33 PM.png"),
            name: "Screenshot 2026-02-23 at 1.22.33 PM.png",
            ext: "png",
            modifiedAt: Date(),
            isHidden: false,
            isDirectory: false,
            isSymlink: false,
            isLocked: false
        )

        XCTAssertEqual(classifier.classify(file), .screenshots)
    }

    func testDocumentClassified() {
        let file = FileCandidate(
            url: URL(fileURLWithPath: "/tmp/report.pdf"),
            name: "report.pdf",
            ext: "pdf",
            modifiedAt: Date(),
            isHidden: false,
            isDirectory: false,
            isSymlink: false,
            isLocked: false
        )

        XCTAssertEqual(classifier.classify(file), .documents)
    }
}
