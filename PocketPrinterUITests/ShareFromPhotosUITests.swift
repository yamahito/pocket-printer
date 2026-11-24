import XCTest

/// Scenario 1: sharing one photo from Photos opens Pocket Printer's print sheet.
/// Runs in the simulator against the real Photos app and its sample photos.
@MainActor
final class ShareFromPhotosUITests: XCTestCase {
    var photos: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.mobileslideshow") }

    func testSharingOnePhotoOpensThePrintSheet() throws {
        continueAfterFailure = false
        // The app (and so its share extension) is installed before Photos is opened.
        XCUIApplication().launch()
        XCUIApplication().terminate()
        photos.launch()
        dismissPhotosWelcome()

        // Photos reopens on the last photo viewed; go back to the library.
        let back = photos.buttons["PUOneUpBarButtonItemIdentifierDone"]
        if back.waitForExistence(timeout: 3) { back.tap() }

        // Open the first photo in the library.
        let firstPhoto = photos.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo,'")).firstMatch
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 15), "No photo in the library.\n\(photos.debugDescription)")
        // Photos' grid images report themselves as not hittable, so tap where the image is.
        firstPhoto.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        // Share it.
        let share = photos.buttons["Share"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 10), "No Share button.\n\(photos.debugDescription)")
        share.tap()

        // Pick Pocket Printer from the row of apps, looking under More if it's not shown.
        let pocketPrinter = shareSheetButton("Pocket Printer")
        XCTAssertTrue(pocketPrinter.exists, "Pocket Printer isn't offered.\n\(photos.debugDescription)")
        pocketPrinter.tap()

        // Given/When/Then: the print sheet shows the preview, style, darkness and Print.
        let print = photos.buttons["printButton"]
        XCTAssertTrue(print.waitForExistence(timeout: 15), "The print sheet didn't open.\n\(photos.debugDescription)")
        XCTAssertTrue(waitUntilEnabled(print), "Print never became available.\n\(photos.debugDescription)")
        XCTAssertTrue(print.isHittable, "Print should be reachable without scrolling, however tall the picture")
        XCTAssertTrue(photos.descendants(matching: .any)["printPreview"].exists, "No preview.\n\(photos.debugDescription)")
        XCTAssertTrue(photos.buttons["Style"].exists || photos.staticTexts["Style"].exists, "No Style picker")
        XCTAssertTrue(photos.sliders.firstMatch.exists, "No darkness slider")
        let screenshot = XCTAttachment(screenshot: photos.screenshot())
        screenshot.name = "Print sheet"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        // Rotate turns this picture: the preview swaps between tall and wide.
        let preview = photos.descendants(matching: .any)["printPreview"]
        let before = preview.frame
        photos.buttons["rotateButton"].tap()
        XCTAssertTrue(waitUntilEnabled(print))
        let after = preview.frame
        XCTAssertNotEqual(before.height > before.width, after.height > after.width, "Rotate didn't turn the preview")
        XCTAssertTrue(print.isHittable)
        let turned = XCTAttachment(screenshot: photos.screenshot())
        turned.name = "Turned"
        turned.lifetime = .keepAlways
        add(turned)

        // Cancel closes the sheet without printing.
        photos.buttons["Cancel"].tap()
        XCTAssertTrue(print.waitForNonExistence(timeout: 10))
    }

    private func dismissPhotosWelcome() {
        for title in ["Continue", "Not Now", "OK"] {
            let button = photos.buttons[title]
            if button.waitForExistence(timeout: 2) { button.tap() }
        }
    }

    private func shareSheetButton(_ name: String) -> XCUIElement {
        let direct = photos.buttons[name].firstMatch
        if direct.waitForExistence(timeout: 10) { return direct }
        // Scroll the app row, then try the More list.
        let appRow = photos.collectionViews.firstMatch
        for _ in 0..<3 where !direct.exists { appRow.swipeLeft() }
        if direct.exists { return direct }
        let more = photos.buttons["More"].firstMatch
        if more.exists {
            more.tap()
            let listed = photos.cells[name].firstMatch
            if listed.waitForExistence(timeout: 5) { return listed }
        }
        return direct
    }

    private func waitUntilEnabled(_ element: XCUIElement) -> Bool {
        let enabled = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: element)
        return XCTWaiter.wait(for: [enabled], timeout: 15) == .completed
    }
}
