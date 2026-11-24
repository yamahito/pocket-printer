import XCTest

/// Styles, brightness, contrast and the comparison picture, on the app's own screen.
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

    func testComparingStylesAndKeepingTheSettings() {
        continueAfterFailure = false
        launch("-demoReset")
        XCTAssertFalse(app.sliders["brightnessSlider"].exists, "Nothing to adjust on the test pattern")
        app.buttons["useComparison"].tap()
        capture("Comparison")
        XCTAssertFalse(app.buttons["rotateButton"].exists, "The comparison picture isn't turned")
        XCTAssertTrue(app.navigationBars.buttons["printButton"].isEnabled)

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
        app.buttons["useComparison"].tap()
        scroll(to: style)
        XCTAssertTrue("\(style.label) \(style.value ?? "")".contains("Crisp"), style.debugDescription)
        scroll(to: contrast)
        XCTAssertEqual([value("brightnessSlider"), value("contrastSlider")], saved)

        app.buttons["resetTone"].tap()
        XCTAssertFalse(app.buttons["resetTone"].isEnabled)
        XCTAssertNotEqual(value("brightnessSlider"), saved[0])
        XCTAssertNotEqual(value("contrastSlider"), saved[1])

        // Back to the test pattern.
        let testPattern = app.buttons["Use Test Pattern"]
        for _ in 0..<6 where !(testPattern.exists && testPattern.isHittable) { app.swipeDown() }
        testPattern.tap()
        XCTAssertTrue(testPattern.waitForNonExistence(timeout: 5))
    }
}
