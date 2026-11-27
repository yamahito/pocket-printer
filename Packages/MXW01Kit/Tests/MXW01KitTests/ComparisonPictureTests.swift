import Foundation
import Testing
@testable import MXW01Kit

@MainActor
@Suite("Comparing styles on paper")
struct ComparisonPictureTests {
    func rows(_ image: MonochromeImage, _ range: Range<Int>) -> [Bool] {
        range.flatMap { y in (0..<MonochromeImage.width).map { image[$0, y] } }
    }

    @Test("Given the comparison picture, then it shows the gradient and the ball-and-block picture in the selected style",
          arguments: DitherMode.allCases)
    func showsBothParts(mode: DitherMode) {
        let composer = PrintComposer(mode: mode)
        composer.useComparisonPicture()
        #expect(rows(composer.preview, ComparisonPicture.gradientRows) == Dither.apply(mode, to: ComparisonPicture.gradient))
        #expect(rows(composer.preview, ComparisonPicture.pictureRows) == Dither.apply(mode, to: ComparisonPicture.picture))
        #expect(rows(composer.preview, ComparisonPicture.labelRows).contains(true))
    }

    @Test("Its label says the style, brightness and contrast",
          arguments: [(DitherMode.atkinson, Tone(brightness: 10, contrast: -5), "Crisp · brightness +10 · contrast -5"),
                      (.floydSteinberg, Tone(), "Photo · brightness 0 · contrast 0")])
    func label(mode: DitherMode, tone: Tone, expected: String) {
        #expect(ComparisonPicture.label(mode: mode, tone: tone) == expected)
    }

    @Test("Given the longest label, then it fits inside the paper, clear of the edges", arguments: DitherMode.allCases)
    func longestLabelFits(mode: DitherMode) {
        let image = ComparisonPicture.make(mode: mode, tone: Tone(brightness: -100, contrast: -100))
        for y in ComparisonPicture.labelRows {
            #expect((0..<4).allSatisfy { !image[$0, y] && !image[383 - $0, y] })
        }
    }

    @Test("Given any style, brightness and contrast, then the label prints whole, not cut short",
          arguments: DitherMode.allCases)
    func labelIsWhole(mode: DitherMode) {
        for brightness in stride(from: -100, through: 100, by: 5) {
            for contrast in stride(from: -100, through: 100, by: 5) {
                let label = ComparisonPicture.label(mode: mode, tone: Tone(brightness: brightness, contrast: contrast))
                #expect(StripText.fits(label, size: ComparisonPicture.labelSize, minimumSize: ComparisonPicture.labelMinimumSize), "\(label)")
            }
        }
    }

    @Test("Given the comparison picture, when I change style, brightness or contrast, then the picture and its label follow")
    func follows() {
        let composer = PrintComposer()
        composer.useComparisonPicture()
        let first = composer.preview
        composer.mode = .bayer
        let second = composer.preview
        composer.tone = Tone(brightness: 30)
        let third = composer.preview
        composer.tone = Tone(brightness: 30, contrast: 30)
        for (a, b) in [(first, second), (second, third), (third, composer.preview)] {
            #expect(rows(a, ComparisonPicture.labelRows) != rows(b, ComparisonPicture.labelRows))
            #expect(rows(a, ComparisonPicture.pictureRows) != rows(b, ComparisonPicture.pictureRows))
        }
        #expect(composer.preview.height == first.height)
    }

    @Test("Given the comparison picture, when I tap Print, then it prints as one normal 1-bit job at the chosen darkness, the same size for every style",
          arguments: DitherMode.allCases)
    func printsAsOneJob(mode: DitherMode) async {
        let composer = PrintComposer(mode: mode)
        composer.useComparisonPicture()
        let printer = FakePrinter()
        let book = PrinterBook(defaults: UserDefaults(suiteName: "test.\(UUID().uuidString)")!)
        let controller = PrinterController(transport: printer, book: book, timings: .fast)
        await controller.print(composer.raster, intensity: 77)
        #expect(await printer.dataSent == PrintRaster(composer.preview).bytes)
        #expect(await printer.dataSent.count == 228 * 48)
        let commands = await printer.commandIDs
        #expect(commands.filter { $0 == 0xA9 }.count == 1)
        let writes = await printer.writes
        #expect(writes.contains(.command(Command.setIntensity(77).bytes)))
        #expect(writes.contains(.command(Command.printRequest(lineCount: 228).bytes)))
    }

    @Test("Given the comparison picture, then it isn't turned, and a chosen picture or the test pattern replaces it")
    func replaced() async {
        let composer = PrintComposer()
        #expect(!composer.hasChosenPicture)
        composer.useComparisonPicture()
        let before = composer.preview
        #expect(!composer.hasChosenPicture)
        await composer.turn()
        #expect(composer.preview == before)
        await composer.load(TestImages.make(width: 384, height: 40) { _, _ in TestImages.black })
        #expect(composer.hasChosenPicture)
        composer.useComparisonPicture()
        #expect(composer.preview == before)
        composer.useTestPattern()
        #expect(composer.preview == TestPattern.make())
    }
}
