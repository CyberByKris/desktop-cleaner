import XCTest
@testable import DesktopCleaner

final class AgeFilterTests: XCTestCase {
    func testAgeDaysZeroForFutureOrNow() {
        let now = Date()
        XCTAssertEqual(CleanupService.ageDays(since: now, now: now), 0)
        XCTAssertEqual(CleanupService.ageDays(since: now.addingTimeInterval(60), now: now), 0)
    }

    func testAgeDaysFloor() {
        let now = Date()
        let thirtyDaysAgo = now.addingTimeInterval(-30 * 86_400 - 5)
        XCTAssertEqual(CleanupService.ageDays(since: thirtyDaysAgo, now: now), 30)
    }
}
