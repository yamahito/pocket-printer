import Foundation
import Testing
@testable import MXW01Kit

@MainActor
@Suite("Printing from the share sheet")
struct ShareSheetFlowTests {
    let printer = FakePrinter()
    let settings = SharedSettings(defaults: UserDefaults(suiteName: "test.\(UUID().uuidString)")!)
    let photo = TestImages.make(width: 384, height: 60) { x, _ in x < 192 ? TestImages.black : TestImages.white }

    func makeFlow(retryDelay: Duration = .milliseconds(5)) -> ShareSheetFlow {
        let controller = PrinterController(
            transport: printer, book: settings.printers, timings: .fast,
            idleTimeout: .seconds(60), retryDelay: retryDelay, maxConnectAttempts: 3)
        return ShareSheetFlow(printer: controller, settings: settings, closeDelay: .milliseconds(20))
    }

    func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<500 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
        try #require(condition())
    }

    @Test("Given the printer has no paper, when I print from the sheet, then it asks for paper, and Cancel leaves the sheet open")
    func outOfPaper() async {
        await printer.update { $0.statusReply = NotificationTests.statusPacket(flag: 1, errorCode: 1) }
        let flow = makeFlow()
        await flow.load(photo)
        await flow.print()
        guard case .outOfPaper = flow.printer.prompt else { Issue.record("no out-of-paper prompt"); return }
        await flow.printer.cancelPrint()
        #expect(!flow.shouldClose)
        #expect(flow.printer.job == .idle)
    }

    @Test("Given I share an image, then the sheet shows it with the saved style")
    func usesSavedStyle() async throws {
        settings.ditherMode = .threshold
        let flow = makeFlow()
        await flow.load(photo)
        // Rotate is on by default, so the landscape sample photo is turned.
        let grey = try ImagePreparation.prepare(photo, rotateLandscape: true).grey
        #expect(flow.composer.preview == MonochromeImage(grey, mode: .threshold))
    }

    @Test("Changing the style in the sheet saves it for the app too")
    func styleIsSaved() {
        let flow = makeFlow()
        flow.mode = .threshold
        #expect(flow.composer.mode == .threshold)
        #expect(settings.ditherMode == .threshold)
    }

    @Test("Changing the darkness in the sheet prints with it and saves it for the app too")
    func darknessIsSaved() async {
        settings.intensity = 0x42
        let flow = makeFlow()
        #expect(flow.intensity == 0x42)
        flow.intensity = 0x40
        #expect(settings.intensity == 0x40)
        await flow.load(photo)
        await flow.print()
        #expect(await printer.writes.first == .command(Command.setIntensity(0x40).bytes))
    }

    @Test("Given I tap Print, then it prints with the saved darkness, shows Printed, and the sheet closes itself")
    func printsAndCloses() async {
        settings.intensity = 0x42
        let flow = makeFlow()
        await flow.load(photo)
        #expect(!flow.shouldClose)
        await flow.print()
        #expect(flow.printer.job == .finished(.completed))
        #expect(await printer.writes.first == .command(Command.setIntensity(0x42).bytes))
        #expect(await printer.dataSent == flow.composer.raster.bytes)
        #expect(flow.shouldClose)
    }

    @Test("Given the print fails, then the sheet stays open to show why")
    func staysOpenOnFailure() async {
        await printer.update { $0.statusReply = NotificationTests.realNoPaperStatus }
        let flow = makeFlow()
        await flow.load(photo)
        await flow.print()
        #expect(flow.printer.job == .failed(.printer(.outOfPaper)))
        #expect(!flow.shouldClose)
    }

    @Test("Given a print is being sent, then the sheet can't be dismissed until it finishes")
    func lockedWhileSending() async throws {
        await printer.update { $0.dataWriteDelay = .milliseconds(5) }
        let flow = makeFlow()
        await flow.load(photo)
        #expect(flow.canDismiss)
        let job = Task { await flow.print() }
        try await waitUntil { flow.printer.job == .printing }
        #expect(!flow.canDismiss)
        await job.value
        #expect(flow.canDismiss)
    }

    @Test("Given the sheet closes after printing, then the printer is released straight away")
    func releasesPrinterOnClose() async {
        let flow = makeFlow()
        await flow.load(photo)
        await flow.print()
        #expect(await printer.disconnectCount == 0)
        await flow.sheetClosed()
        #expect(await printer.disconnectCount == 1)
    }

    @Test("Given the sheet closes while waiting for the printer, then the app stops trying")
    func closingStopsRetrying() async throws {
        await printer.update { $0.connectResults = Array(repeating: .failure(.printerUnavailable), count: 3) }
        let flow = makeFlow(retryDelay: .seconds(30))
        await flow.load(photo)
        let job = Task { await flow.print() }
        try await waitUntil { flow.printer.prompt == .switchOn }
        await flow.sheetClosed()
        await job.value
        #expect(flow.printer.job == .idle)
        #expect(await printer.connectRequests.count == 1)
    }

    @Test("The sheet uses the saved Rotate setting, and changing it there saves it for the app")
    func rotateInSheet() async {
        settings.rotateLandscape = false
        let flow = makeFlow()
        #expect(!flow.composer.rotatesLandscape)
        await flow.setRotatesLandscape(true)
        #expect(flow.composer.rotatesLandscape)
        #expect(settings.rotateLandscape)
    }

    @Test("Given two saved printers, when I switch in the sheet, then it prints there and the app follows")
    func switchInSheet() async {
        settings.printers.add(PrinterID("study"), name: "Study")
        settings.printers.add(PrinterID("kitchen"), name: "Kitchen")
        let flow = makeFlow()
        #expect(flow.printers.active?.name == "Kitchen")
        flow.printers.activate(PrinterID("study"))
        await flow.load(photo)
        await flow.print()
        #expect(await printer.connectRequests == [PrinterID("study")])
        #expect(settings.printers.active?.name == "Study")
    }
}
