import XCTest

/// The app's own screen.
@MainActor
final class AppUITests: XCTestCase {
    func testPrintIsInReachButWaitsForAPicture() {
        let app = XCUIApplication()
        app.launch()
        let print = app.navigationBars.buttons["printButton"]
        XCTAssertTrue(print.waitForExistence(timeout: 10))
        XCTAssertTrue(print.isHittable)
        XCTAssertFalse(print.isEnabled, "There is nothing to print until a picture is chosen")
        XCTAssertTrue(app.staticTexts["previewHint"].exists, app.debugDescription)
        XCTAssertFalse(app.buttons["rotateButton"].exists, "There is nothing to turn")
        XCTAssertFalse(app.buttons["Use Test Pattern"].exists, "Test prints live on the Printers screen")
        XCTAssertFalse(app.buttons["Use Comparison Picture"].exists)
        app.swipeUp()
        XCTAssertTrue(print.isHittable, "Print should stay in reach after scrolling")
        XCTAssertTrue(app.staticTexts["jobStatus"].isHittable, "The status should stay in view after scrolling")
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "App"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
