import Foundation
import Testing
@testable import MXW01Kit

@MainActor
@Suite("Choosing what to print")
struct PrintComposerTests {
    /// A 384-wide gradient, so the two dither modes give visibly different results.
    let gradient = TestImages.make(width: 384, height: 40) { x, _ in
        let level = UInt8(x * 255 / 383)
        return TestImages.RGBA(r: level, g: level, b: level, a: 255)
    }

    @Test("Before any image is chosen, the preview is the test pattern")
    func startsWithTestPattern() {
        let composer = PrintComposer()
        #expect(composer.preview == .monochrome(TestPattern.make()))
    }

    @Test("Given I've chosen an image, then the preview shows the dithered result exactly as it will print")
    func previewIsDitheredImage() async throws {
        let composer = PrintComposer(mode: .floydSteinberg)
        await composer.load(gradient)
        let expected = MonochromeImage(try ImagePreparation.prepare(gradient).grey, mode: .floydSteinberg)
        #expect(composer.preview == .monochrome(expected))
        #expect(composer.raster == PrintRaster(expected))
    }

    @Test("Given I switch between Floyd–Steinberg and threshold, then the preview updates")
    func switchingModeUpdatesPreview() async throws {
        let composer = PrintComposer(mode: .floydSteinberg)
        await composer.load(gradient)
        let dithered = composer.preview
        composer.mode = .threshold
        let grey = try ImagePreparation.prepare(gradient).grey
        #expect(composer.preview == .monochrome(MonochromeImage(grey, mode: .threshold)))
        #expect(composer.preview != dithered)
    }

    @Test("Given a very tall image, then the app says it was shortened")
    func shortenedNotice() async {
        let tall = TestImages.make(width: 100, height: 9000) { _, _ in TestImages.white }
        let composer = PrintComposer()
        await composer.load(tall)
        #expect(composer.notice == "This image is longer than 1 metre, so only the top metre will print.")
    }

    @Test("Given a file that isn't an image, when I choose it, then the app says it can't read it and keeps the previous choice")
    func unreadableFile() async {
        let composer = PrintComposer()
        await composer.load(Data("hello".utf8))
        #expect(composer.errorMessage == ImageError.unreadable.message)
        #expect(composer.preview == .monochrome(TestPattern.make()))
    }

    @Test("Choosing a good image after a bad one clears the error")
    func goodImageClearsError() async {
        let composer = PrintComposer()
        await composer.load(Data("hello".utf8))
        await composer.load(gradient)
        #expect(composer.errorMessage == nil)
    }

    @Test("Going back to the test pattern shows it again")
    func backToTestPattern() async {
        let composer = PrintComposer()
        await composer.load(gradient)
        composer.useTestPattern()
        #expect(composer.preview == .monochrome(TestPattern.make()))
        #expect(composer.notice == nil)
    }

    @Test("Given I've chosen an image, when I tap Print, then exactly the previewed image is sent to the printer")
    func printsTheChosenImage() async {
        let printer = FakePrinter()
        let controller = PrinterController(transport: printer, book: .forTests(), timings: .fast)
        let composer = PrintComposer()
        await composer.load(gradient)
        await controller.print(composer.raster, intensity: 0x5D)
        #expect(controller.job == .finished(.completed))
        #expect(await printer.dataSent == PrintRaster(composer.preview).bytes)
    }

    @Test("Given I share a PDF with several pages, then the sheet says only the first page will print")
    func multiPagePDFNotice() async {
        let composer = PrintComposer()
        await composer.load(TestImages.pdf(width: 200, height: 300, pages: 3, blackTop: 10))
        #expect(composer.notice == "Page 1 of 3 will print.")
    }

    @Test("A one-page PDF needs no notice")
    func singlePagePDF() async {
        let composer = PrintComposer()
        await composer.load(TestImages.pdf(width: 200, height: 300, pages: 1, blackTop: 10))
        #expect(composer.notice == nil)
        #expect(composer.errorMessage == nil)
    }

    @Test("Given Rotate is on, when I choose a landscape picture, then the preview shows it turned")
    func previewIsTurned() async {
        let landscape = TestImages.make(width: 800, height: 400) { _, _ in TestImages.white }
        let composer = PrintComposer(rotatesLandscape: true)
        await composer.load(landscape)
        #expect(composer.preview.height == 768)
    }

    @Test("Given a landscape picture is chosen, when I switch Rotate off, then the preview shows it unturned")
    func switchingRotateOff() async {
        let landscape = TestImages.make(width: 800, height: 400) { _, _ in TestImages.white }
        let composer = PrintComposer(rotatesLandscape: true)
        await composer.load(landscape)
        await composer.setRotatesLandscape(false)
        #expect(!composer.rotatesLandscape)
        #expect(composer.preview.height == 192)
    }

    // MARK: Rotate button

    let portrait = TestImages.make(width: 400, height: 800) { _, _ in TestImages.white }

    @Test("Each tap of Rotate turns the picture a quarter turn, and four taps bring it back")
    func rotateTaps() async {
        let composer = PrintComposer()
        await composer.load(portrait)
        let original = composer.preview
        await composer.turn()
        #expect(composer.preview.height == 192)
        #expect(composer.raster == PrintRaster(composer.preview))
        for _ in 0..<3 { await composer.turn() }
        #expect(composer.preview == original)
    }

    @Test("Rotate doesn't change Turn Landscape to Fit, and a new picture starts unturned")
    func rotateIsPerPicture() async {
        let composer = PrintComposer(rotatesLandscape: true)
        await composer.load(portrait)
        await composer.turn()
        #expect(composer.rotatesLandscape)
        await composer.load(portrait)
        #expect(composer.preview.height == 768)
    }

    @Test("Changing Turn Landscape to Fit starts afresh")
    func settingResetsTurns() async {
        let composer = PrintComposer(rotatesLandscape: true)
        await composer.load(portrait)
        await composer.turn()
        await composer.setRotatesLandscape(false)
        #expect(composer.preview.height == 768)
    }

    @Test("A file that can't be read leaves the turned picture alone")
    func failureKeepsTurn() async {
        let composer = PrintComposer()
        await composer.load(portrait)
        await composer.turn()
        await composer.load(Data("hello".utf8))
        #expect(composer.preview.height == 192)
        await composer.turn()
        #expect(composer.preview.height == 768)
    }

    @Test("Two quick taps of Rotate both count")
    func quickTaps() async {
        let composer = PrintComposer()
        await composer.load(portrait)
        async let first: Void = composer.turn()
        async let second: Void = composer.turn()
        _ = await (first, second)
        #expect(composer.preview.height == 768)
        #expect(!composer.isLoading)
    }

    @Test("Rotate does nothing to the test pattern")
    func rotateTestPattern() async {
        let composer = PrintComposer()
        await composer.turn()
        #expect(composer.preview == .monochrome(TestPattern.make()))
    }

    // MARK: Greyscale test strip

    @Test("Given no picture is chosen, when I choose the greyscale test strip, then the preview and the print are the strip")
    func greyscaleStrip() async {
        let composer = PrintComposer()
        composer.useGreyscaleStrip()
        #expect(composer.preview == .greyscale(GreyscaleStrip.make()))
        #expect(composer.raster == PrintRaster(GreyscaleStrip.make()))
        #expect(!composer.hasPicture)
        await composer.turn()
        #expect(composer.preview == .greyscale(GreyscaleStrip.make()))
    }

    @Test("Given the strip is showing, when I change style, choose a picture or go back to the test pattern, then each does what it says")
    func leavingTheStrip() async {
        let composer = PrintComposer()
        composer.useGreyscaleStrip()
        composer.mode = .threshold
        #expect(composer.preview == .greyscale(GreyscaleStrip.make()))
        await composer.load(gradient)
        #expect(composer.hasPicture)
        composer.useGreyscaleStrip()
        composer.useTestPattern()
        #expect(composer.preview == .monochrome(TestPattern.make()))
    }

    @Test("Given no picture is chosen, when I choose the comparison strip, then the preview and the print are that strip")
    func comparisonStrip() {
        let composer = PrintComposer()
        composer.useComparisonStrip()
        #expect(composer.preview == .greyscale(ComparisonStrip.make()))
        #expect(composer.raster == PrintRaster(ComparisonStrip.make()))
        #expect(!composer.hasPicture)
    }
}
