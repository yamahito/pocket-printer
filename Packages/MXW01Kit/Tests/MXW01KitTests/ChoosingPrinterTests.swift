import Foundation
import Testing
@testable import MXW01Kit

@MainActor
@Suite("Printing to the active printer")
struct ChoosingPrinterTests {
    let transport = FakePrinter()
    let book = PrinterBook.forTests()
    let raster = PrintRaster(TestPattern.make())
    let kitchen = PrinterID("kitchen-id")
    let study = PrinterID("study-id")

    func makeController(retryDelay: Duration = .milliseconds(5)) -> PrinterController {
        PrinterController(
            transport: transport, book: book, timings: .fast,
            idleTimeout: .seconds(60), retryDelay: retryDelay, maxConnectAttempts: 3)
    }

    func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<500 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
        try #require(condition())
    }

    func saveBoth() {
        book.add(study, name: "Study")
        book.add(kitchen, name: "Kitchen")
    }

    @Test("Given no saved printer, when I print, then the first one found is saved as MXW01 and becomes active")
    func firstFoundIsSaved() async {
        await makeController().print(raster, intensity: 50)
        #expect(book.printers == [SavedPrinter(id: PrinterID("fake-printer"), name: "MXW01")])
        #expect(book.active?.id == PrinterID("fake-printer"))
    }

    @Test("Given two saved printers and the active one is off, when I print, then only the active one is tried")
    func onlyTheActiveOne() async {
        saveBoth()
        await transport.update { $0.connectResults = Array(repeating: .failure(.printerUnavailable), count: 3) }
        await makeController().print(raster, intensity: 50)
        #expect(await transport.connectRequests == [kitchen, kitchen, kitchen])
        #expect(await transport.dataSent.isEmpty)
    }

    @Test("Given the app is still connected to one printer, when I switch and print, then it lets go and prints to the other")
    func switchWhileConnected() async {
        saveBoth()
        let controller = makeController()
        await controller.print(raster, intensity: 50)
        book.activate(study)
        await controller.print(raster, intensity: 50)
        #expect(await transport.connectRequests == [kitchen, study])
        #expect(await transport.disconnectCount == 1)
    }

    @Test("Given the share sheet switched printer, when I print in the app, then it uses that one")
    func followsOtherProcess() async {
        let suite = "test.\(UUID().uuidString)"
        let app = PrinterBook(defaults: UserDefaults(suiteName: suite)!)
        app.add(study, name: "Study")
        app.add(kitchen, name: "Kitchen")
        let controller = PrinterController(transport: transport, book: app, timings: .fast)
        PrinterBook(defaults: UserDefaults(suiteName: suite)!).activate(study)
        await controller.print(raster, intensity: 50)
        #expect(await transport.connectRequests == [study])
    }

    @Test("Given I'm being asked to switch one on, when the active printer changes, then the job still goes where it was sent")
    func jobKeepsItsPrinter() async throws {
        saveBoth()
        await transport.update { $0.connectResults = [.failure(.printerUnavailable)] }
        let controller = makeController(retryDelay: .milliseconds(300))
        let job = Task { await controller.print(raster, intensity: 50) }
        try await waitUntil { controller.prompt == .switchOn }
        book.activate(study)
        await job.value
        #expect(await transport.connectRequests == [kitchen, kitchen])
    }

    @Test("Given the active printer is off, then the dialogue names it")
    func namedPrompt() async throws {
        saveBoth()
        await transport.update { $0.connectResults = Array(repeating: .failure(.printerUnavailable), count: 3) }
        let controller = makeController(retryDelay: .milliseconds(300))
        let job = Task { await controller.print(raster, intensity: 50) }
        try await waitUntil { controller.prompt == .switchOn }
        #expect(controller.promptTitle == "Switch on Kitchen")
        await job.value
        #expect(controller.promptTitle == "Couldn't reach Kitchen")
    }

    @Test("Given no printer is saved, then the dialogue says your printer")
    func unnamedPrompt() async {
        await transport.update { $0.connectResults = Array(repeating: .failure(.printerNotFound), count: 3) }
        let controller = makeController()
        await controller.print(raster, intensity: 50)
        #expect(controller.promptTitle == "Couldn't reach your printer")
    }

    // MARK: Find

    @Test("When I tap Find, then nearby printers are listed, closest first")
    func findListsClosestFirst() async {
        await transport.update { $0.nearby = [
            DiscoveredPrinter(id: PrinterID("far-00AA"), name: "MXW01", signal: -80),
            DiscoveredPrinter(id: PrinterID("near-11BB"), name: "MXW01", signal: -40),
        ] }
        let controller = makeController()
        await controller.find()
        #expect(controller.found.map(\.id.rawValue) == ["near-11BB", "far-00AA"])
        #expect(!controller.isFinding)
        #expect(controller.findError == nil)
    }

    @Test("A connected printer is released before looking, as it can't be seen while connected")
    func findReleasesFirst() async {
        let controller = makeController()
        await controller.print(raster, intensity: 50)
        await controller.find()
        #expect(await transport.disconnectCount == 1)
        #expect(controller.connection == .disconnected)
    }

    @Test("Given nothing is nearby, when I tap Find, then it says so, but not before looking or when something was found")
    func foundNothing() async {
        let controller = makeController()
        #expect(!controller.foundNothing)
        await controller.find()
        #expect(controller.foundNothing)
        await transport.update { $0.nearby = [DiscoveredPrinter(id: PrinterID("x"), name: "MXW01", signal: -40)] }
        await controller.find()
        #expect(!controller.foundNothing)
    }

    @Test("Given Bluetooth is off, when I tap Find, then it says so")
    func findWithBluetoothOff() async {
        await transport.update { $0.findError = .bluetoothOff }
        let controller = makeController()
        await controller.find()
        #expect(controller.findError == .bluetoothOff)
    }

    @Test("Given a find is under way, then another print doesn't start until it ends")
    func findIsBusy() async throws {
        await transport.update { $0.findDelay = .milliseconds(300) }
        let controller = makeController()
        let task = Task { await controller.find() }
        try await waitUntil { controller.isFinding }
        #expect(controller.isBusy)
        await controller.print(raster, intensity: 50)
        #expect(await transport.connectRequests.isEmpty)
        await task.value
        #expect(!controller.isBusy)
    }

    @Test("The list is built from repeated sightings: latest signal, closest first, unreadable signals last")
    func sightings() {
        var scan = PrinterScan()
        scan.saw(PrinterID("a"), name: "MXW01", signal: -50)
        scan.saw(PrinterID("b"), name: "MXW01", signal: -60)
        scan.saw(PrinterID("c"), name: "MXW01", signal: 127)  // CoreBluetooth's "no reading"
        scan.saw(PrinterID("b"), name: "MXW01", signal: -30)
        scan.saw(PrinterID("a"), name: "MXW01", signal: 127)  // keeps the earlier reading
        #expect(scan.results.map(\.id.rawValue) == ["b", "a", "c"])
        #expect(scan.results.map(\.signal) == [-30, -50, nil])
    }

    @Test("A printer not yet named is labelled with part of its identifier, so two can be told apart")
    func label() {
        #expect(DiscoveredPrinter(id: PrinterID("0E1F-c3a9"), name: "MXW01", signal: -40).label == "MXW01 · C3A9")
    }

    @Test("Given the app wrongly believes it has lost a printer, when I tap Find, then it is let go anyway, or it would stay hidden")
    func findReleasesAStaleLink() async {
        await transport.update { $0.claimsDisconnectedAfterDataChunks = 3 }
        let controller = makeController()
        await controller.print(raster, intensity: 50)
        #expect(controller.connection == .disconnected)
        await controller.find()
        #expect(await transport.isConnected == false)
    }

    @Test("Given the app wrongly believes it has lost a printer, when it goes to the background, then it is let go anyway")
    func backgroundReleasesAStaleLink() async {
        await transport.update { $0.claimsDisconnectedAfterDataChunks = 3 }
        let controller = makeController()
        await controller.print(raster, intensity: 50)
        await controller.enteredBackground()
        #expect(await transport.isConnected == false)
    }

    // MARK: Identify

    @Test("When I tap Identify, then that printer prints a short strip with its name and is let go, and nothing is saved")
    func identify() async {
        book.add(kitchen, name: "Kitchen")
        let controller = makeController()
        await controller.identify(study, name: "MXW01 · C3A9", intensity: 50)
        #expect(await transport.connectRequests == [study])
        #expect(await transport.dataSent == PrintRaster(IdentifyStrip.make("MXW01 · C3A9")).bytes)
        #expect(await transport.disconnectCount == 1)
        #expect(controller.connection == .disconnected)
        #expect(controller.job == .finished(.completed))
        #expect(book.printers.map(\.id) == [kitchen])
    }

    @Test("Given no printer is saved, when I tap Identify, then it still isn't saved")
    func identifySavesNothing() async {
        await makeController().identify(study, name: "x", intensity: 50)
        #expect(book.printers.isEmpty)
    }

    @Test("Given Identify can't reach the printer, when I tap Try Again, then it tries that printer again, not the active one")
    func identifyRetry() async {
        book.add(kitchen, name: "Kitchen")
        await transport.update { $0.connectResults = Array(repeating: .failure(.printerUnavailable), count: 3) }
        let controller = makeController()
        await controller.identify(study, name: "Study", intensity: 50)
        #expect(controller.promptTitle == "Couldn't reach Study")
        await controller.retry()
        #expect(await transport.connectRequests == [study, study, study, study])
        #expect(controller.job == .finished(.completed))
        #expect(await transport.isConnected == false)
    }

    // MARK: Test prints

    @Test("When I tap Print Test Pattern for a saved printer, then that printer prints the test pattern at the current darkness and is let go, and the active printer stays the same")
    func printTestPattern() async {
        saveBoth()
        let controller = makeController()
        await controller.printTestPattern(on: study, name: "Study", intensity: 61)
        #expect(await transport.connectRequests == [study])
        #expect(await transport.dataSent == PrintRaster(TestPattern.make()).bytes)
        let writes = await transport.writes
        #expect(writes.contains(.command(Command.setIntensity(61).bytes)))
        #expect(await transport.isConnected == false)
        #expect(controller.job == .finished(.completed))
        #expect(book.active?.id == kitchen)
    }

    @Test("When I tap Print Style Comparison for a saved printer, then it prints the picture in every style with the chosen brightness and contrast, as one job, and is let go")
    func printStyleComparison() async {
        saveBoth()
        let tone = Tone(brightness: 25, contrast: 25)
        let controller = makeController()
        await controller.printStyleComparison(on: study, name: "Study", tone: tone, intensity: 61)
        #expect(await transport.connectRequests == [study])
        #expect(await transport.dataSent == PrintRaster(ComparisonPicture.everyStyle(tone: tone)).bytes)
        #expect(await transport.commandIDs.filter { $0 == 0xA9 }.count == 1)
        #expect(await transport.isConnected == false)
        #expect(book.active?.id == kitchen)
    }

    @Test("Given a test print can't reach the printer, when I tap Try Again, then it tries that printer again with the same print")
    func testPrintRetry() async {
        saveBoth()
        await transport.update { $0.connectResults = Array(repeating: .failure(.printerUnavailable), count: 3) }
        let controller = makeController()
        await controller.printTestPattern(on: study, name: "Study", intensity: 50)
        #expect(controller.promptTitle == "Couldn't reach Study")
        await controller.retry()
        #expect(await transport.connectRequests == [study, study, study, study])
        #expect(await transport.dataSent == PrintRaster(TestPattern.make()).bytes)
    }

    @Test("The strip has the name in black on white, fits the paper however long it is, and leaves a margin")
    func strip() {
        for name in ["K", "A very long printer name that could never fit at full size on narrow paper"] {
            let image = IdentifyStrip.make(name)
            #expect(image.height >= 90)
            #expect(image.height <= 160)
            var black: [Int] = []
            for y in 0..<image.height { for x in 0..<MonochromeImage.width where image[x, y] { black.append(x) } }
            #expect(black.count > 20)
            #expect(black.min()! >= 8)
            #expect(black.max()! < MonochromeImage.width - 8)
        }
        #expect(IdentifyStrip.make("Kitchen") != IdentifyStrip.make("Study"))
    }
}
