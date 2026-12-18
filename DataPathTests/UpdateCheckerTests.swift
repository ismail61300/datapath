import XCTest
@testable import DataPath

final class UpdateCheckerTests: XCTestCase {
    func testVersionOrder() {
        XCTAssertTrue(UpdateChecker.isNewer("0.2.0", than: "0.1.9"))
        XCTAssertTrue(UpdateChecker.isNewer("v1.10", than: "1.9"))
        XCTAssertFalse(UpdateChecker.isNewer("0.1.0", than: "0.1"))
        XCTAssertFalse(UpdateChecker.isNewer("1.0-beta", than: "0.1"))
    }

    func testDailyCheckSchedule() {
        XCTAssertFalse(UpdateChecker.shouldCheck(optedIn: false, atLaunch: true, lastSuccess: 0, now: 1_000_000))
        XCTAssertTrue(UpdateChecker.shouldCheck(optedIn: true, atLaunch: true, lastSuccess: 999_999, now: 1_000_000))
        XCTAssertFalse(UpdateChecker.shouldCheck(optedIn: true, atLaunch: false, lastSuccess: 999_999, now: 1_000_000))
        XCTAssertTrue(UpdateChecker.shouldCheck(optedIn: true, atLaunch: false, lastSuccess: 0, now: 1_000_000))
    }
}
