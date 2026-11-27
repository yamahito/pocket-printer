import XCTest

/// Styles, brightness and contrast, on the app's own screen and the Printers screen.
@MainActor
final class StylesUITests: XCTestCase {
    private let app = XCUIApplication()

    override func tearDown() async throws {
        app.launchArguments = ["-demoReset"]
        app.launch()
        app.terminate()
    }

    private func launch(_ arguments: String...) {
        app.launchArguments = arguments
        app.launch()
    }

    private func scroll(to element: XCUIElement) {
        for _ in 0..<6 where !(element.exists && element.isHittable) { app.swipeUp() }
        XCTAssertTrue(element.exists && element.isHittable, app.debugDescription)
    }

    private func value(_ name: String) -> String { app.sliders[name].value as? String ?? "" }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testChoosingStylesAndKeepingTheSettings() {
        continueAfterFailure = false
        launch("-demoReset", "-demoTwoSaved")

        // Given nothing has been changed, the style is Photo; the others are in order.
        let style = app.buttons["stylePicker"]
        scroll(to: style)
        XCTAssertTrue("\(style.label) \(style.value ?? "")".contains("Photo"), style.debugDescription)
        style.tap()
        let names = ["Photo (Floyd–Steinberg)", "Crisp (Atkinson)", "Pattern (Bayer)", "Text (threshold)"]
        let last = app.buttons[names[3]]
        XCTAssertTrue(last.waitForExistence(timeout: 5), app.debugDescription)
        capture("Styles")
        let tops = names.map { app.buttons[$0].firstMatch.frame.minY }
        XCTAssertEqual(tops, tops.sorted())
        app.buttons["Crisp (Atkinson)"].tap()

        // Brightness and contrast, then kept after opening the app again.
        let contrast = app.sliders["contrastSlider"]
        scroll(to: contrast)
        XCTAssertFalse(app.buttons["resetTone"].isEnabled)
        app.sliders["brightnessSlider"].adjust(toNormalizedSliderPosition: 0.75)
        contrast.adjust(toNormalizedSliderPosition: 0.3)
        XCTAssertTrue(app.buttons["resetTone"].isEnabled)
        let saved = [value("brightnessSlider"), value("contrastSlider")]
        capture("Adjusted")

        app.terminate()
        launch()
        scroll(to: style)
        XCTAssertTrue("\(style.label) \(style.value ?? "")".contains("Crisp"), style.debugDescription)
        scroll(to: contrast)
        XCTAssertEqual([value("brightnessSlider"), value("contrastSlider")], saved)

        // The Printers screen has the same brightness and contrast, for the style comparison.
        let printers = app.buttons["printersLink"]
        for _ in 0..<6 where !(printers.exists && printers.isHittable) { app.swipeDown() }
        printers.tap()
        let reset = app.buttons["resetTone"]
        scroll(to: reset)
        XCTAssertEqual([value("brightnessSlider"), value("contrastSlider")], saved)
        capture("Printers screen")
        reset.tap()
        XCTAssertFalse(reset.isEnabled)

        // And a change there shows on the main screen.
        app.navigationBars.buttons.firstMatch.tap()
        scroll(to: contrast)
        XCTAssertNotEqual(value("brightnessSlider"), saved[0])
        XCTAssertNotEqual(value("contrastSlider"), saved[1])
        XCTAssertFalse(app.buttons["resetTone"].isEnabled)
    }
}
