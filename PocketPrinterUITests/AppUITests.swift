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

    func testAcknowledgementsShowEachProjectsLicence() {
        let app = XCUIApplication()
        app.launch()
        let link = app.buttons["acknowledgementsLink"]
        for _ in 0..<5 where !link.isHittable { app.swipeUp() }
        link.tap()
        XCTAssertTrue(app.navigationBars["Acknowledgements"].waitForExistence(timeout: 5))
        for project in ["MXW01-catprinter", "pd01printer", "meowprint"] {
            let licence = app.buttons["licence-\(project)"]
            for _ in 0..<5 where !licence.isHittable { app.swipeUp() }
            XCTAssertTrue(licence.exists, "\(project) should be credited")
            licence.tap()
            let notice = app.staticTexts["notice-\(project)"]
            XCTAssertTrue(notice.waitForExistence(timeout: 5))
            XCTAssertTrue(notice.label.hasPrefix("MIT License"), "\(project) should show its MIT notice")
        }
    }
}
