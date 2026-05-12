import XCTest
@testable import DesktopCleaner

final class PathBuilderTests: XCTestCase {
    func testDestinationDirectoryShape() {
        let builder = PathBuilder()
        var comps = DateComponents()
        comps.year = 2026
        comps.month = 2
        comps.day = 1
        let date = Calendar.current.date(from: comps) ?? Date()

        let root = URL(fileURLWithPath: "/tmp/Target")
        let out = builder.destinationDirectory(root: root, category: .screenshots, date: date)

        XCTAssertTrue(out.path.contains("/Screenshots/2026/2 - February"))
    }
}
