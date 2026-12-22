import Testing
@testable import MXW01Kit

@MainActor
@Suite("Printer connection and jobs")
struct PrinterControllerTests {
    let printer = FakePrinter()
    let book = PrinterBook.forTests()
    let raster = PrintRaster(TestPattern.make())

    func makeController(idleTimeout: Duration = .seconds(60)) -> PrinterController {
        PrinterController(
            transport: printer, book: book, timings: .fast,
            idleTimeout: idleTimeout, retryDelay: .milliseconds(5), maxConnectAttempts: 3)
    }

    @Test("Given a successful print, then the job is finished and the printer is remembered")
    func rememberPrinter() async {
        let controller = makeController()
        await controller.print(raster, intensity: 0x5D)
        #expect(controller.job == .finished(.completed))
        #expect(book.active?.id == PrinterID("fake-printer"))
    }

    @Test("Given a printer was used before, when I tap Print, then the app reconnects to that printer")
    func reconnectToRemembered() async {
        book.add(PrinterID("kitchen-printer"), name: "Kitchen")
        let controller = makeController()
        await controller.print(raster, intensity: 0x5D)
        #expect(await printer.connectRequests == [PrinterID("kitchen-printer")])
    }

    @Test("Given a print has completed, when the idle timeout passes, then the app disconnects")
    func idleDisconnect() async throws {
        let controller = makeController(idleTimeout: .milliseconds(50))
        await controller.print(raster, intensity: 0x5D)
        #expect(await printer.disconnectCount == 0)
        #expect(controller.connection == .connected)
        // Wait for the timer to fire rather than guessing how long a busy test machine takes.
        for _ in 0..<500 where controller.connection != .disconnected {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(await printer.disconnectCount == 1)
        #expect(controller.connection == .disconnected)
    }

    @Test("Given a second print before the idle timeout, then the connection is reused")
    func reuseConnection() async {
        let controller = makeController()
        await controller.print(raster, intensity: 0x5D)
        await controller.print(raster, intensity: 0x5D)
        #expect(await printer.connectRequests.count == 1)
        #expect(await printer.disconnectCount == 0)
    }

    @Test("Given a connected printer, when the app goes to the background, then it disconnects")
    func backgroundDisconnect() async {
        let controller = makeController()
        await controller.print(raster, intensity: 0x5D)
        await controller.enteredBackground()
        #expect(await printer.disconnectCount == 1)
        #expect(controller.connection == .disconnected)
    }

    @Test("Given the printer is in use by another device, when I print, then the app retries and prints once it is free")
    func retryWhileBusy() async {
        await printer.update { $0.connectResults = [.failure(.printerUnavailable), .failure(.printerUnavailable), .success(PrinterID("p"))] }
        let controller = makeController()
        await controller.print(raster, intensity: 0x5D)
        #expect(await printer.connectRequests.count == 3)
        #expect(controller.job == .finished(.completed))
    }

    @Test("Given the printer stays unavailable, when I print, then the app says it may be off or in use by another device")
    func busyGivesUp() async {
        await printer.update { $0.connectResults = Array(repeating: .failure(.printerUnavailable), count: 5) }
        let controller = makeController()
        await controller.print(raster, intensity: 0x5D)
        #expect(controller.job == .failed(.connection(.printerUnavailable)))
        #expect(PrintError.connection(.printerUnavailable).message
                == "Printer not available. It may be switched off or in use by another device.")
        #expect(await printer.connectRequests.count == 3)
    }

    @Test("Given Bluetooth is off, when I print, then the app says so without retrying")
    func bluetoothOff() async {
        await printer.update { $0.connectResults = [.failure(.bluetoothOff)] }
        let controller = makeController()
        await controller.print(raster, intensity: 0x5D)
        #expect(controller.job == .failed(.connection(.bluetoothOff)))
        #expect(await printer.connectRequests.count == 1)
    }

    @Test("Given the printer reports no paper, then the message says out of paper")
    func outOfPaperMessage() async {
        await printer.update { $0.statusReply = NotificationTests.statusPacket(flag: 1, errorCode: 9) }
        let controller = makeController()
        await controller.print(raster, intensity: 0x5D)
        #expect(controller.job == .failed(.printer(.outOfPaper)))
        #expect(PrintError.printer(.outOfPaper).message == "Out of paper.")
    }

    @Test("Given the printer drops the connection during a job, then the next print reconnects")
    func reconnectAfterDrop() async {
        await printer.update { $0.disconnectsAfterDataChunks = 5 }
        let controller = makeController()
        await controller.print(raster, intensity: 0x5D)
        #expect(controller.job == .failed(.disconnected))
        #expect(controller.connection == .disconnected)
        await printer.update { $0.disconnectsAfterDataChunks = nil }
        await controller.print(raster, intensity: 0x5D)
        #expect(controller.job == .finished(.completed))
        #expect(await printer.connectRequests.count == 2)
    }

    @Test("Given the device found isn't an MXW01, when I print, then the app says so without retrying")
    func notAnMXW01() async {
        await printer.update { $0.connectResults = [.failure(.notAnMXW01)] }
        let controller = makeController()
        await controller.print(raster, intensity: 0x5D)
        #expect(controller.job == .failed(.connection(.notAnMXW01)))
        #expect(PrintError.connection(.notAnMXW01).message
                == "Connected, but the device doesn't look like a printer this app can use.")
        #expect(await printer.connectRequests.count == 1)
    }
}
