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

    func testGreyscaleStripShowsInThePreview() {
        let app = XCUIApplication()
        app.launch()
        let strip = app.buttons["greyscaleStripButton"]
        XCTAssertTrue(strip.waitForExistence(timeout: 10))
        strip.tap()
        XCTAssertTrue(app.buttons["Use Test Pattern"].waitForExistence(timeout: 5))
        XCTAssertFalse(strip.exists)
        XCTAssertFalse(app.buttons["rotateButton"].exists, "There is nothing to turn on the test strip")
        XCTAssertTrue(app.navigationBars.buttons["printButton"].isEnabled)
        app.swipeUp()
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Greyscale strip"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testComparisonStripShowsInThePreview() {
        let app = XCUIApplication()
        app.launch()
        let strip = app.buttons["comparisonStripButton"]
        XCTAssertTrue(strip.waitForExistence(timeout: 10))
        strip.tap()
        XCTAssertTrue(app.buttons["Use Test Pattern"].waitForExistence(timeout: 5))
        XCTAssertFalse(strip.exists)
        XCTAssertTrue(app.navigationBars.buttons["printButton"].isEnabled)
        app.swipeUp()
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Comparison strip"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
