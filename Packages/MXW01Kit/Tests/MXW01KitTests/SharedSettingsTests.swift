import Foundation
import Testing
@testable import MXW01Kit

@MainActor
@Suite("Settings shared between the app and the share sheet")
struct SharedSettingsTests {
    let suiteName = "test.\(UUID().uuidString)"
    var store: UserDefaults { UserDefaults(suiteName: suiteName)! }

    @Test("With nothing saved yet, darkness is 93, the style is Photo and there is no printer")
    func defaults() {
        let settings = SharedSettings(defaults: store)
        #expect(settings.intensity == 0x5D)
        #expect(settings.ditherMode == .floydSteinberg)
        #expect(settings.printers.active == nil)
    }

    @Test("A darkness saved outside 1–100, as earlier versions allowed, comes back within it",
          arguments: [(0, UInt8(1)), (255, UInt8(100)), (150, UInt8(100)), (40, UInt8(40))])
    func savedDarknessIsKeptInRange(saved: (stored: Int, read: UInt8)) {
        store.set(saved.stored, forKey: "intensity")
        #expect(SharedSettings(defaults: store).intensity == saved.read)
    }

    @Test("The darkness range is 1 to 100")
    func darknessRange() {
        #expect(Darkness.range == 1...100)
    }

    @Test("Given I change darkness and style in the app, then the share sheet uses the new values")
    func appToShareSheet() {
        let app = SharedSettings(defaults: store)
        app.intensity = 60
        app.ditherMode = .threshold
        let shareSheet = SharedSettings(defaults: store)
        #expect(shareSheet.intensity == 60)
        #expect(shareSheet.ditherMode == .threshold)
    }

    @Test("Given the share sheet has printed, then the app reconnects to the same printer")
    func rememberedPrinterIsShared() async {
        let shareSheet = SharedSettings(defaults: store)
        let controller = PrinterController(transport: FakePrinter(), book: shareSheet.printers, timings: .fast)
        await controller.print(PrintRaster(TestPattern.make()), intensity: 0x5D)
        let app = SharedSettings(defaults: store)
        #expect(app.printers.active?.id == PrinterID("fake-printer"))
    }

    @Test("Only settings are stored in the shared container, never image data")
    func onlySettingsStored() async {
        let settings = SharedSettings(defaults: store)
        settings.intensity = 100
        settings.ditherMode = .threshold
        let composer = PrintComposer(mode: settings.ditherMode)
        await composer.load(TestImages.make(width: 50, height: 50) { _, _ in TestImages.black })
        let controller = PrinterController(transport: FakePrinter(), book: settings.printers, timings: .fast)
        await controller.print(composer.raster, intensity: settings.intensity)
        let stored = Set(store.persistentDomain(forName: suiteName)?.keys ?? [:].keys)
        #expect(!stored.isEmpty)
        #expect(stored.isSubset(of: SharedSettings.keys))
    }

    @Test("Rotate starts on, and switching it off in the app switches it off in the share sheet")
    func rotateSetting() {
        let app = SharedSettings(defaults: store)
        #expect(app.rotateLandscape)
        app.rotateLandscape = false
        #expect(!SharedSettings(defaults: store).rotateLandscape)
    }
}
