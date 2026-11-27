import XCTest

/// The Printers screen, with pretend printers as the simulator has no Bluetooth.
@MainActor
final class PrintersUITests: XCTestCase {
    private func launch(_ argument: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [argument]
        app.launch()
        return app
    }

    override func tearDown() async throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demoReset"]
        app.launch()
        app.terminate()
    }

    private func capture(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testFindAddAndNameAPrinter() {
        let app = launch("-demoPrinters")
        app.buttons["printersLink"].tap()
        app.buttons["findPrinters"].tap()
        let near = app.staticTexts["MXW01 · 11CE"]
        let far = app.staticTexts["MXW01 · B0BB"]
        XCTAssertTrue(near.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertLessThan(near.frame.minY, far.frame.minY, "The closest should be first")
        XCTAssertTrue(app.staticTexts["PD01 · CAFE"].exists, "Each printer shows its real model")
        XCTAssertTrue(app.staticTexts["GB03 · D00D"].exists)
        XCTAssertTrue(app.staticTexts["Not supported"].exists)
        XCTAssertEqual(app.buttons.matching(identifier: "Add").count, 3, "An unsupported model can't be added")
        capture("Found", app)

        app.buttons["Add"].firstMatch.tap()
        let name = app.alerts.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(name.value as? String, "MXW01")
        name.tap()
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 10) + "Kitchen")
        app.alerts.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Kitchen"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.buttons["Kitchen"].isSelected)
        XCTAssertTrue(app.staticTexts["Added"].exists)
        capture("Added", app)

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["printersLink"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["printersLink"].label.contains("Kitchen"), app.buttons["printersLink"].label)

        app.navigationBars.buttons["printButton"].tap()
        XCTAssertTrue(app.alerts["Switch on Kitchen"].waitForExistence(timeout: 10), app.debugDescription)
        capture("Switch on", app)
        app.alerts.buttons["Cancel"].tap()
    }

    func testSwitchRenameAndRemove() {
        let app = launch("-demoTwoSaved")
        app.buttons["printersLink"].tap()
        XCTAssertTrue(app.buttons["Kitchen"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Kitchen"].isSelected)
        app.buttons["Study"].tap()
        XCTAssertTrue(app.buttons["Study"].isSelected)
        XCTAssertFalse(app.buttons["Kitchen"].isSelected)

        app.buttons["Options for Study"].tap()
        app.buttons["Rename"].tap()
        let name = app.alerts.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 10) + "Office")
        app.alerts.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Office"].waitForExistence(timeout: 5))

        app.buttons["Options for Office"].tap()
        app.buttons["Remove"].tap()
        let confirm = app.buttons["Remove"].firstMatch
        XCTAssertTrue(app.staticTexts["Remove Office?"].waitForExistence(timeout: 5), app.debugDescription)
        confirm.tap()
        XCTAssertTrue(app.buttons["Office"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Kitchen"].isSelected, "Another saved printer becomes active")
        capture("Removed", app)
    }

    func testIdentifyAsksForThatPrinterOnThePrintersScreen() {
        let app = launch("-demoTwoSaved")
        app.buttons["printersLink"].tap()
        XCTAssertTrue(app.buttons["Study"].waitForExistence(timeout: 5))
        app.buttons["Options for Study"].tap()
        app.buttons["Identify"].tap()
        XCTAssertTrue(app.alerts["Switch on Study"].waitForExistence(timeout: 10), app.debugDescription)
        app.alerts.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Kitchen"].isSelected, "Identify doesn't change the active printer")
    }

    func testTestPrintsAskForThatPrinterOnThePrintersScreen() {
        let app = launch("-demoTwoSaved")
        app.buttons["printersLink"].tap()
        XCTAssertTrue(app.buttons["Study"].waitForExistence(timeout: 5))
        for print in ["Print Test Pattern", "Print Style Comparison"] {
            app.buttons["Options for Study"].tap()
            capture("Options", app)
            app.buttons[print].tap()
            XCTAssertTrue(app.alerts["Switch on Study"].waitForExistence(timeout: 10), "\(print): \(app.debugDescription)")
            app.alerts.buttons["Cancel"].tap()
            XCTAssertTrue(app.buttons["Kitchen"].isSelected, "\(print) doesn't change the active printer")
        }
    }

    func testNoStyleComparisonSettingsWithoutAPrinter() {
        let app = launch("-demoPrinters")
        app.buttons["printersLink"].tap()
        XCTAssertTrue(app.buttons["findPrinters"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.sliders["brightnessSlider"].exists, "Nothing to print a comparison on yet")
    }

    func testBatteryLevelsAfterPrinterNames() {
        let app = launch("-demoTwoSaved")
        let link = app.buttons["printersLink"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        XCTAssertTrue(link.label.contains("Kitchen") && link.label.contains("86%"), link.label)
        XCTAssertFalse(link.label.contains("last seen"), "Last seen is only on the Printers screen")
        capture("Main screen battery", app)

        link.tap()
        let kitchen = app.buttons["Kitchen"]
        XCTAssertTrue(kitchen.waitForExistence(timeout: 5))
        let kitchenValue = kitchen.value as? String ?? ""
        XCTAssertTrue(kitchenValue.contains("Battery 86%"), kitchenValue)
        XCTAssertFalse(kitchenValue.contains("last seen"), "Heard from just now")
        let studyValue = app.buttons["Study"].value as? String ?? ""
        XCTAssertTrue(studyValue.contains("Battery 15%"), studyValue)
        XCTAssertTrue(studyValue.contains("last seen 3 hours ago"), studyValue)
        capture("Printers battery", app)
    }
}
