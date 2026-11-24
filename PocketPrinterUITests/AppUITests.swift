import XCTest

/// The app's own screen.
@MainActor
final class AppUITests: XCTestCase {
    func testPrintIsInReachAsSoonAsTheAppOpens() {
        let app = XCUIApplication()
        app.launch()
        let print = app.navigationBars.buttons["printButton"]
        XCTAssertTrue(print.waitForExistence(timeout: 10))
        XCTAssertTrue(print.isHittable)
        XCTAssertTrue(print.isEnabled)
        XCTAssertFalse(app.buttons["rotateButton"].exists, "There is nothing to turn on the test pattern")
        app.swipeUp()
        XCTAssertTrue(print.isHittable, "Print should stay in reach after scrolling")
        XCTAssertTrue(app.staticTexts["jobStatus"].isHittable, "The status should stay in view after scrolling")
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "App"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
