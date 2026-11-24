import Foundation
import Testing
@testable import MXW01Kit

@MainActor
@Suite("Brightness and contrast")
struct ToneTests {
    let suiteName = "test.\(UUID().uuidString)"
    var settings: SharedSettings { SharedSettings(defaults: UserDefaults(suiteName: suiteName)!) }
    let gradient = TestImages.make(width: 384, height: 40) { x, _ in
        let level = UInt8(x * 255 / 383)
        return TestImages.RGBA(r: level, g: level, b: level, a: 255)
    }
    nonisolated static let ramp = GreyImage(width: 256, height: 1, pixels: (0...255).map { UInt8($0) })
    nonisolated static let extremes = [-100, 100].flatMap { b in [-100, 100].map { Tone(brightness: b, contrast: $0) } }

    func dots(_ tone: Tone, _ mode: DitherMode) -> Int {
        Dither.apply(mode, to: tone.apply(to: UnchangedOutputTests.picture)).filter { $0 }.count
    }

    @Test("Given brightness and contrast at 0, then every grey is unchanged")
    func neutral() {
        #expect(Tone() == Tone(brightness: 0, contrast: 0))
        #expect(Tone().apply(to: Self.ramp) == Self.ramp)
    }

    @Test("Given any style, when brightness is above 0, then there are fewer black dots, and below 0, more",
          arguments: DitherMode.allCases)
    func brightness(mode: DitherMode) {
        #expect(dots(Tone(brightness: 50), mode) < dots(Tone(), mode))
        #expect(dots(Tone(brightness: -50), mode) > dots(Tone(), mode))
    }

    @Test("Given contrast above 0, then light tones get lighter and dark tones darker, and below 0, the reverse")
    func contrast() {
        let more = Tone(contrast: 50).apply(to: Self.ramp).pixels
        let less = Tone(contrast: -50).apply(to: Self.ramp).pixels
        #expect(more[64] < 64 && more[192] > 192)
        #expect(less[64] > 64 && less[192] < 192)
    }

    @Test("Given any brightness and contrast, then blank paper stays blank, solid black stays solid, and tones stay in order",
          arguments: extremes)
    func endsStay(tone: Tone) {
        let out = tone.apply(to: Self.ramp).pixels
        #expect(out.first == 0 && out.last == 255)
        #expect(out == out.sorted())
    }

    @Test("Values outside -100 to 100 come back within it")
    func clamped() {
        #expect(Tone(brightness: 300, contrast: -300) == Tone(brightness: 100, contrast: -100))
    }

    @Test("Given a chosen picture, when I change brightness or contrast, then the preview changes and what prints matches it",
          arguments: [Tone(brightness: 40), Tone(contrast: 40)])
    func previewFollows(tone: Tone) async throws {
        let composer = PrintComposer()
        await composer.load(gradient)
        let before = composer.preview
        composer.tone = tone
        let grey = try ImagePreparation.prepare(gradient).grey
        #expect(composer.preview != before)
        #expect(composer.preview == MonochromeImage(tone.apply(to: grey), mode: .floydSteinberg))
        #expect(composer.raster == PrintRaster(composer.preview))
        composer.tone = Tone()
        #expect(composer.preview == before)
    }

    @Test("Brightness and contrast never change the built-in test pattern")
    func testPatternUnchanged() {
        let composer = PrintComposer()
        composer.tone = Tone(brightness: -80, contrast: 80)
        #expect(composer.preview == TestPattern.make())
    }

    @Test("Given I set brightness and contrast, when I next open the app or share sheet, then they are kept")
    func kept() {
        #expect(settings.tone == Tone())
        settings.tone = Tone(brightness: 25, contrast: -15)
        #expect(settings.tone == Tone(brightness: 25, contrast: -15))
    }

    @Test("Given I set them in the share sheet, then they apply to this print and are kept, until Reset returns both to 0")
    func shareSheet() async throws {
        settings.tone = Tone(brightness: 25)
        let controller = PrinterController(transport: FakePrinter(), book: settings.printers, timings: .fast)
        let flow = ShareSheetFlow(printer: controller, settings: settings)
        #expect(flow.composer.tone == Tone(brightness: 25))
        flow.tone = Tone(brightness: 10, contrast: 30)
        #expect(flow.composer.tone == Tone(brightness: 10, contrast: 30))
        #expect(settings.tone == Tone(brightness: 10, contrast: 30))
        flow.tone = Tone()
        #expect(settings.tone == Tone())
        #expect(SharedSettings.keys.isSuperset(of: ["brightness", "contrast"]))
    }
}
