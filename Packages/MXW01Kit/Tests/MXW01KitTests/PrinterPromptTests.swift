import Testing
@testable import MXW01Kit

@MainActor
@Suite("Asking for the printer to be switched on")
struct PrinterPromptTests {
    let printer = FakePrinter()
    let raster = PrintRaster(TestPattern.make())

    /// Waits until `condition` holds, rather than guessing how long things take.
    func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<500 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
        try #require(condition())
    }

    func makeController(retryDelay: Duration = .milliseconds(5)) -> PrinterController {
        PrinterController(
            transport: printer, memory: InMemoryPrinterMemory(), timings: .fast,
            idleTimeout: .seconds(60), retryDelay: retryDelay, maxConnectAttempts: 3,
            firstConnectTimeout: .seconds(4), connectTimeout: .seconds(8))
    }

    @Test("Given the printer can't be reached on the first attempt, when I print, then the app asks me to switch it on and keeps trying")
    func asksToSwitchOnWhileRetrying() async throws {
        await printer.update { $0.connectResults = [.failure(.printerUnavailable)] }
        let controller = makeController(retryDelay: .milliseconds(500))
        let job = Task { await controller.print(raster, intensity: 0x5D) }
        try await waitUntil { controller.prompt == .switchOn }
        await job.value
        #expect(await printer.connectRequests.count == 2)
    }

    @Test("Given the switch-on prompt is showing, when the printer connects, then the prompt goes away by itself and the job prints")
    func promptClosesWhenConnected() async {
        await printer.update { $0.connectResults = [.failure(.printerUnavailable), .success(PrinterID("p"))] }
        let controller = makeController()
        await controller.print(raster, intensity: 0x5D)
        #expect(controller.prompt == nil)
        #expect(controller.job == .finished(.completed))
        #expect(await printer.dataSent == raster.bytes)
    }

    @Test("A printer that isn't found at all is retried too, since it is probably switched off")
    func notFoundIsRetried() async {
        await printer.update { $0.connectResults = [.failure(.printerNotFound), .success(PrinterID("p"))] }
        let controller = makeController()
        await controller.print(raster, intensity: 0x5D)
        #expect(controller.job == .finished(.completed))
    }

    @Test("Given the switch-on prompt is showing, when I tap Cancel, then the app stops trying and nothing prints")
    func cancelStopsTrying() async throws {
        await printer.update { $0.connectResults = Array(repeating: .failure(.printerUnavailable), count: 3) }
        // A long pause between attempts, so Cancel always lands while the app is waiting to retry.
        let controller = makeController(retryDelay: .seconds(30))
        let job = Task { await controller.print(raster, intensity: 0x5D) }
        try await waitUntil { controller.prompt == .switchOn }
        controller.cancelConnecting()
        #expect(controller.prompt == nil)
        await job.value
        #expect(controller.job == .idle)
        #expect(controller.prompt == nil)
        #expect(await printer.connectRequests.count == 1)
        #expect(await printer.dataSent.isEmpty)
    }

    @Test("Given every attempt fails, then the prompt says the printer couldn't be reached")
    func unreachableAfterAllAttempts() async {
        await printer.update { $0.connectResults = Array(repeating: .failure(.printerUnavailable), count: 3) }
        let controller = makeController()
        await controller.print(raster, intensity: 0x5D)
        #expect(controller.prompt == .unreachable)
    }

    @Test("Given the printer couldn't be reached, when I tap Try Again, then the same image prints")
    func tryAgainReprints() async {
        await printer.update { $0.connectResults = Array(repeating: .failure(.printerUnavailable), count: 3) }
        let controller = makeController()
        await controller.print(raster, intensity: 0x42)
        controller.dismissPrompt()
        await controller.retry()
        #expect(controller.job == .finished(.completed))
        #expect(await printer.dataSent == raster.bytes)
        #expect(await printer.writes.first == .command(Command.setIntensity(0x42).bytes))
    }

    @Test("Given the printer couldn't be reached, when I tap Cancel, then the prompt closes and the app is ready again")
    func dismissUnreachable() async {
        await printer.update { $0.connectResults = Array(repeating: .failure(.printerUnavailable), count: 3) }
        let controller = makeController()
        await controller.print(raster, intensity: 0x5D)
        controller.dismissPrompt()
        #expect(controller.prompt == nil)
        #expect(controller.job == .idle)
    }

    @Test("Given Bluetooth is off or not allowed, then the prompt says so without retrying",
          arguments: [ConnectionError.bluetoothOff, .bluetoothUnauthorized])
    func bluetoothPrompt(error: ConnectionError) async {
        await printer.update { $0.connectResults = [.failure(error)] }
        let controller = makeController()
        await controller.print(raster, intensity: 0x5D)
        #expect(controller.prompt == .bluetooth(error))
        #expect(await printer.connectRequests.count == 1)
    }

    @Test("The first connection attempt gives up after 4 seconds so the prompt appears quickly; later attempts wait 8")
    func shorterFirstTimeout() async {
        await printer.update { $0.connectResults = [.failure(.printerUnavailable), .failure(.printerUnavailable), .success(PrinterID("p"))] }
        let controller = makeController()
        await controller.print(raster, intensity: 0x5D)
        #expect(await printer.connectTimeouts == [.seconds(4), .seconds(8), .seconds(8)])
    }

    @Test("Cancel does nothing once printing has started")
    func cancelIgnoredWhilePrinting() async {
        let controller = makeController()
        await controller.print(raster, intensity: 0x5D)
        controller.cancelConnecting()
        #expect(controller.job == .finished(.completed))
    }
}
