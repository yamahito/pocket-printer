import Foundation
import Testing
@testable import MXW01Kit

/// A clock the tests can set.
final class TestClock: @unchecked Sendable {
    var now = Date(timeIntervalSince1970: 1_800_000_000)
}

@MainActor
@Suite("Battery levels")
struct BatteryTests {
    let transport = FakePrinter()
    let book = PrinterBook.forTests()
    let clock = TestClock()
    let kitchen = PrinterID("kitchen-id")
    let study = PrinterID("study-id")
    let raster = PrintRaster(TestPattern.make())

    func makeController(transport: some PrinterTransport) -> PrinterController {
        let clock = clock
        return PrinterController(
            transport: transport, book: book, timings: .fast,
            idleTimeout: .seconds(60), retryDelay: .milliseconds(5), maxConnectAttempts: 3,
            now: { clock.now })
    }

    func makeController() -> PrinterController { makeController(transport: transport) }

    func saveBoth() {
        book.add(study, name: "Study")
        book.add(kitchen, name: "Kitchen")
    }

    // MARK: Reading the replies

    @Test("An MXW01's status reply gives the percentage, and its low-battery error says it's low")
    func mxw01Replies() {
        let ready = PrinterNotification(bytes: NotificationTests.statusPacket(battery: 0x56))!
        #expect(BatteryObservation.mxw01(statusPayload: ready.payload) == BatteryObservation(percent: 86, isLow: false))
        let low = PrinterNotification(bytes: NotificationTests.statusPacket(flag: 1, errorCode: 8, battery: 9))!
        #expect(BatteryObservation.mxw01(statusPayload: low.payload) == BatteryObservation(percent: 9, isLow: true))
        #expect(BatteryObservation.mxw01(statusPayload: [0, 0, 0]) == nil)
    }

    @Test("A PD01's state reply gives no percentage, only the low flag (08)",
          arguments: [([UInt8]([0x00, 0x00, 0xD7]), false), ([0x08, 0x03, 0xE1], true), ([0x11, 0x03, 0xE1], false)])
    func pd01Replies(payload: [UInt8], isLow: Bool) {
        #expect(BatteryObservation.pd01(statePayload: payload) == BatteryObservation(percent: nil, isLow: isLow))
    }

    // MARK: Showing it

    @Test("Under 20%, or low, it's shown in red")
    func worrying() {
        let seen = clock.now
        #expect(BatteryReading(percent: 19, isLow: false, seen: seen).isWorrying)
        #expect(!BatteryReading(percent: 20, isLow: false, seen: seen).isWorrying)
        #expect(BatteryReading(percent: nil, isLow: true, seen: seen).isWorrying)
    }

    @Test("After an hour without a new reading, it's shown greyed out")
    func stale() {
        let reading = BatteryReading(percent: 60, isLow: false, seen: clock.now)
        #expect(!reading.isStale(at: clock.now.addingTimeInterval(59 * 60)))
        #expect(reading.isStale(at: clock.now.addingTimeInterval(61 * 60)))
    }

    @Test("Given a printer has never given a percentage or a warning, then nothing is shown")
    func nothingToShow() {
        #expect(!BatteryReading(percent: nil, isLow: false, seen: clock.now).isShown)
        #expect(BatteryReading(percent: 0, isLow: false, seen: clock.now).isShown)
    }

    // MARK: Keeping it

    @Test("A reading is kept for a saved printer, shared through the App Group, and goes when the printer is removed")
    func kept() {
        let defaults = UserDefaults(suiteName: "test.\(UUID().uuidString)")!
        let app = PrinterBook(defaults: defaults)
        app.add(kitchen, name: "Kitchen")
        let reading = BatteryReading(percent: 70, isLow: false, seen: clock.now)
        app.recordBattery(reading, for: kitchen)
        app.recordBattery(reading, for: study)
        let shareSheet = PrinterBook(defaults: defaults)
        #expect(shareSheet.battery(for: kitchen) == reading)
        #expect(shareSheet.battery(for: study) == nil, "Only saved printers")
        #expect(shareSheet.printers == [SavedPrinter(id: kitchen, name: "Kitchen")])
        shareSheet.remove(kitchen)
        app.add(kitchen, name: "Kitchen")
        #expect(app.battery(for: kitchen) == nil)
    }

    @Test("Given I print on an MXW01, then its battery level is kept with the time")
    func printRecordsMXW01() async {
        saveBoth()
        await transport.update { $0.statusReply = NotificationTests.statusPacket(battery: 0x56) }
        await makeController().print(raster, intensity: 50)
        #expect(book.battery(for: kitchen) == BatteryReading(percent: 86, isLow: false, seen: clock.now))
        #expect(book.battery(for: study) == nil)
    }

    @Test("Given an MXW01's battery is too low to print, then the reading still says it's low")
    func lowBatteryFailure() async {
        saveBoth()
        await transport.update { $0.statusReply = NotificationTests.statusPacket(flag: 1, errorCode: 8, battery: 4) }
        let controller = makeController()
        await controller.print(raster, intensity: 50)
        #expect(controller.job == .failed(.printer(.lowBattery)))
        #expect(book.battery(for: kitchen) == BatteryReading(percent: 4, isLow: true, seen: clock.now))
    }

    @Test("Given I print on a PD01, then a reading is kept, but with no percentage there's nothing to show")
    func printRecordsPD01() async {
        let pd01 = FakePD01()
        book.add(kitchen, name: "Pink", model: .pd01)
        await makeController(transport: pd01).print(raster, intensity: 50)
        let reading = book.battery(for: kitchen)
        #expect(reading?.percent == nil)
        #expect(reading?.isShown == false)
    }

    // MARK: Checking when the app or share sheet opens

    @Test("When the app or share sheet opens, then it connects to the active printer, asks only for its status, keeps the level and lets it go")
    func check() async {
        saveBoth()
        await transport.update { $0.statusReply = NotificationTests.statusPacket(battery: 0x40) }
        let controller = makeController()
        await controller.checkBattery()
        #expect(await transport.connectRequests == [kitchen])
        #expect(await transport.commandIDs == [CommandID.getStatus.rawValue])
        #expect(await transport.isConnected == false)
        #expect(book.battery(for: kitchen)?.percent == 64)
        #expect(controller.job == .idle)
        #expect(controller.connection == .disconnected)
    }

    @Test("Given a PD01 is active, then the check asks for its state and nothing else")
    func checkPD01() async {
        let pd01 = FakePD01()
        book.add(kitchen, name: "Pink", model: .pd01)
        await makeController(transport: pd01).checkBattery()
        #expect(await pd01.ids == [PD01.stateID])
        #expect(await pd01.isConnected == false)
        #expect(book.battery(for: kitchen) != nil)
    }

    @Test("Given the printer is off, out of range or in use, when the check runs, then it tries once, says nothing, and the last reading stays")
    func checkUnreachable() async {
        saveBoth()
        let earlier = BatteryReading(percent: 50, isLow: false, seen: clock.now.addingTimeInterval(-7200))
        book.recordBattery(earlier, for: kitchen)
        await transport.update { $0.connectResults = [.failure(.printerUnavailable)] }
        let controller = makeController()
        await controller.checkBattery()
        #expect(await transport.connectRequests == [kitchen])
        #expect(controller.job == .idle)
        #expect(controller.prompt == nil)
        #expect(book.battery(for: kitchen) == earlier)
    }

    @Test("Given the printer is out of paper, when the check runs, then nothing pops up")
    func checkOutOfPaper() async {
        saveBoth()
        await transport.update { $0.statusReply = NotificationTests.statusPacket(flag: 1, errorCode: 1, battery: 70) }
        let controller = makeController()
        await controller.checkBattery()
        #expect(controller.prompt == nil)
        #expect(book.battery(for: kitchen)?.percent == 70)
    }

    @Test("Given no printer is saved, then the check doesn't look for one")
    func checkWithoutPrinter() async {
        await makeController().checkBattery()
        #expect(await transport.connectRequests.isEmpty)
        #expect(book.printers.isEmpty)
    }

    @Test("Given the share sheet opens, then it checks the active printer's battery")
    func shareSheetChecks() async {
        let settings = SharedSettings(defaults: UserDefaults(suiteName: "test.\(UUID().uuidString)")!)
        settings.printers.add(kitchen, name: "Kitchen")
        let controller = PrinterController(transport: transport, book: settings.printers, timings: .fast)
        let flow = ShareSheetFlow(printer: controller, settings: settings)
        await flow.sheetOpened()
        #expect(await transport.connectRequests == [kitchen])
        #expect(settings.printers.battery(for: kitchen) != nil)
    }

    // MARK: Switching printer

    @Test("When I switch to a different printer, then the check runs for the new one")
    func switching() async {
        saveBoth()
        let controller = makeController()
        await controller.activate(study)
        #expect(book.active?.id == study)
        #expect(await transport.connectRequests == [study])
        #expect(book.battery(for: study) != nil)
    }

    @Test("Tapping the printer that's already active doesn't check again")
    func sameOne() async {
        saveBoth()
        await makeController().activate(kitchen)
        #expect(await transport.connectRequests.isEmpty)
    }

    // MARK: Printing meanwhile

    @Test("Given a check is under way, when I print, then the print takes over and completes")
    func printTakesOver() async throws {
        saveBoth()
        await transport.update { $0.connectDelay = .milliseconds(200) }
        let controller = makeController()
        let check = Task { await controller.checkBattery() }
        try await Task.sleep(for: .milliseconds(20))
        await transport.update { $0.connectDelay = nil }
        await controller.print(raster, intensity: 50)
        await check.value
        #expect(controller.job == .finished(.completed))
        #expect(await transport.dataSent == raster.bytes)
        #expect(controller.connection == .connected, "Still held for the next print, as usual")
    }
}
