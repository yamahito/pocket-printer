import Foundation
import Observation

/// Owns the printer connection: connects to the active printer for each job, retries while
/// the printer is busy, and lets go of it after an idle timeout or when the app goes to the background.
@MainActor
@Observable
public final class PrinterController {
    public enum Connection: Equatable, Sendable {
        case disconnected, connecting, connected
    }

    public enum Job: Equatable, Sendable {
        case idle
        case waitingForPrinter(attempt: Int, of: Int)
        case printing
        case finished(PrintOutcome)
        case failed(PrintError)
    }

    /// Something the person needs to act on, shown as a dialogue.
    public enum Prompt: Equatable, Sendable {
        /// The printer didn't answer; the app is still trying.
        case switchOn
        /// Every attempt failed.
        case unreachable
        case bluetooth(ConnectionError)
        /// The printer says it has no paper.
        case outOfPaper(printer: String)
    }

    public private(set) var connection: Connection = .disconnected
    public private(set) var job: Job = .idle

    public var prompt: Prompt? {
        switch job {
        case .waitingForPrinter:
            return .switchOn
        case .failed(.connection(let error)):
            switch error {
            case .printerUnavailable, .printerNotFound: return .unreachable
            case .bluetoothOff, .bluetoothUnauthorized, .bluetoothUnsupported: return .bluetooth(error)
            case .notAnMXW01, .unsupportedModel: return nil
            }
        case .failed(.printer(.outOfPaper)):
            return .outOfPaper(printer: targetName ?? "the printer")
        default:
            return nil
        }
    }

    /// Names the printer the dialogue is about.
    public var promptTitle: String? {
        let name = targetName ?? "your printer"
        switch prompt {
        case nil: return nil
        case .switchOn: return "Switch on \(name)"
        case .unreachable: return "Couldn't reach \(name)"
        case .bluetooth(.bluetoothOff): return "Bluetooth is off"
        case .bluetooth: return "Bluetooth isn't available"
        case .outOfPaper: return "Out of paper"
        }
    }

    /// The printers seen by the last `find()`, closest first.
    public private(set) var found: [DiscoveredPrinter] = []
    public private(set) var isFinding = false
    public private(set) var findError: ConnectionError?
    /// The last `find()` finished without seeing any printer.
    public private(set) var foundNothing = false

    public let book: PrinterBook

    /// One job: where it goes (the active printer if `printer` is nil) and what it prints.
    private struct Request {
        var raster: PrintRaster
        var intensity: UInt8
        var printer: (id: PrinterID, name: String)?
    }

    private var targetName: String?
    /// The printer we are connected to, so a switch is noticed.
    @ObservationIgnored private var connectedPrinter: PrinterID?
    @ObservationIgnored private var connectedModel = PrinterModel.mxw01
    private let transport: any PrinterTransport
    private let findDuration: Duration
    private let timings: PrintTimings
    private let idleTimeout: Duration
    private let retryDelay: Duration
    private let maxConnectAttempts: Int
    private let firstConnectTimeout: Duration
    private let connectTimeout: Duration
    private let inbox = NotificationInbox()
    private var eventHandlerInstalled = false
    @ObservationIgnored private var idleTask: Task<Void, Never>?
    @ObservationIgnored private var connectTask: Task<Bool, Never>?
    @ObservationIgnored private var lastRequest: Request?
    @ObservationIgnored private var batteryCheck: Task<Void, Never>?
    private let now: @Sendable () -> Date

    public init(
        transport: any PrinterTransport,
        book: PrinterBook,
        timings: PrintTimings = .standard,
        idleTimeout: Duration = .seconds(10),
        retryDelay: Duration = .seconds(3),
        maxConnectAttempts: Int = 5,
        firstConnectTimeout: Duration = .seconds(4),
        connectTimeout: Duration = .seconds(8),
        findDuration: Duration = .seconds(5),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.now = now
        self.transport = transport
        self.book = book
        self.findDuration = findDuration
        self.timings = timings
        self.idleTimeout = idleTimeout
        self.retryDelay = retryDelay
        self.maxConnectAttempts = maxConnectAttempts
        self.firstConnectTimeout = firstConnectTimeout
        self.connectTimeout = connectTimeout
    }

    public var isBusy: Bool {
        switch job {
        case .printing, .waitingForPrinter: true
        default: isFinding || connection == .connecting
        }
    }

    public func print(_ raster: PrintRaster, intensity: UInt8) async {
        await perform(Request(raster: raster, intensity: intensity))
    }

    /// Prints a short strip with `name` on one printer, without making it the active one.
    public func identify(_ id: PrinterID, name: String, intensity: UInt8) async {
        await printBuiltIn(IdentifyStrip.make(name), on: id, name: name, intensity: intensity)
    }

    /// Prints the test pattern on one printer, without making it the active one.
    public func printTestPattern(on id: PrinterID, name: String, intensity: UInt8) async {
        await printBuiltIn(TestPattern.make(), on: id, name: name, intensity: intensity)
    }

    /// Prints the comparison picture in every style on one printer, without making it the active one.
    public func printStyleComparison(on id: PrinterID, name: String, tone: Tone, intensity: UInt8) async {
        await printBuiltIn(ComparisonPicture.everyStyle(tone: tone), on: id, name: name, intensity: intensity)
    }

    /// A built-in print for one printer, which is let go straight afterwards.
    private func printBuiltIn(_ image: MonochromeImage, on id: PrinterID, name: String, intensity: UInt8) async {
        await perform(Request(raster: PrintRaster(image), intensity: intensity, printer: (id, name)))
    }

    /// Looks for nearby printers, filling `found`.
    public func find() async {
        guard !isBusy else { return }
        await stopBatteryCheck()
        isFinding = true
        defer { isFinding = false }
        idleTask?.cancel()
        found = []
        findError = nil
        foundNothing = false
        // A connected printer doesn't advertise, so it wouldn't be seen.
        await disconnect()
        do throws(ConnectionError) {
            found = try await transport.findPrinters(for: findDuration)
            foundNothing = found.isEmpty
            for printer in found {
                if let model = printer.model { book.setModel(model, for: printer.id) }
            }
        } catch {
            findError = error
        }
    }

    private func perform(_ request: Request) async {
        guard !isBusy else { return }
        // A print takes over from a battery check.
        await stopBatteryCheck()
        lastRequest = request
        idleTask?.cancel()
        // Decided once, so a job goes to the printer it was sent to whatever is chosen meanwhile.
        book.reload()
        let target = request.printer?.id ?? book.active?.id
        targetName = request.printer?.name ?? book.active?.name
        await installEventHandler()

        if connection == .connected, connectedPrinter != target {
            await disconnect()
        }
        if connection != .connected {
            let attempt = Task { await self.connect(to: target) }
            connectTask = attempt
            let connected = await attempt.value
            connectTask = nil
            guard connected else { return }
        }

        job = .printing
        let result: Result<PrintOutcome, Error>
        do { result = .success(try await send(request)) } catch { result = .failure(error) }
        // Whatever happened, the printer may have said how its battery is.
        recordBattery()
        switch result {
        case .success(let outcome):
            job = .finished(outcome)
        case .failure(let error as PrintError):
            job = .failed(error)
            if error == .disconnected {
                connection = .disconnected
                return
            }
        case .failure:
            job = .failed(.disconnected)
        }
        if request.printer == nil {
            scheduleIdleDisconnect()
        } else {
            await disconnect()
        }
    }

    /// Prints the last job again, for Try Again.
    public func retry() async {
        guard let lastRequest else { return }
        await perform(lastRequest)
    }

    /// Stops trying to reach the printer. Does nothing once printing has started.
    public func cancelConnecting() {
        guard let connectTask else { return }
        job = .idle
        connectTask.cancel()
        // Abort an attempt that is already in progress.
        Task { await transport.disconnect() }
    }

    /// Cancel in the out-of-paper dialogue: gives up on the job and lets go of the printer.
    public func cancelPrint() async {
        dismissPrompt()
        idleTask?.cancel()
        await disconnect()
    }

    /// Closes the "couldn't reach", out-of-paper or Bluetooth dialogue.
    public func dismissPrompt() {
        guard let prompt, prompt != .switchOn else { return }
        job = .idle
    }

    /// Call when the app moves to the background, so other devices can use the printer.
    public func enteredBackground() async {
        await stopBatteryCheck()
        idleTask?.cancel()
        await disconnect()
    }

    public func disconnect() async {
        // Even if we think nothing is connected: a printer held by mistake is hidden from every device.
        await transport.disconnect()
        connection = .disconnected
    }

    // MARK: Battery

    /// Quietly reads the active printer's battery: one short try, no dialogue whatever happens,
    /// and the printer is let go straight afterwards. If it can't be reached, the last reading stays.
    public func checkBattery() async {
        book.reload()
        guard batteryCheck == nil, !isBusy, connection == .disconnected, let target = book.active?.id else { return }
        let check = Task { await self.readBattery(of: target) }
        batteryCheck = check
        await check.value
        batteryCheck = nil
    }

    /// Makes another saved printer the active one, and reads its battery.
    public func activate(_ id: PrinterID) async {
        guard id != book.active?.id, book.printer(id) != nil else { return }
        book.activate(id)
        await checkBattery()
    }

    private func readBattery(of target: PrinterID) async {
        await installEventHandler()
        do throws(ConnectionError) {
            let printer = try await transport.connect(to: target, timeout: firstConnectTimeout)
            if !Task.isCancelled, let model = try? self.model(of: printer) {
                connectedPrinter = printer.id
                inbox.reset()
                let request: (bytes: [UInt8], replyID: UInt8) = switch model {
                case .mxw01: (Command.getStatus.bytes, CommandID.getStatus.rawValue)
                case .pd01: (PD01Command.state.bytes, PD01.stateID)
                }
                try? await transport.writeCommand(request.bytes)
                _ = try? await inbox.next(id: request.replyID, timeout: timings.replyTimeout)
                if !Task.isCancelled { recordBattery() }
            }
        } catch {
            // Off, out of range or in use elsewhere: say nothing.
        }
        await transport.disconnect()
    }

    /// Ends a battery check early and waits until it has let go of the printer.
    private func stopBatteryCheck() async {
        guard let check = batteryCheck else { return }
        check.cancel()
        await transport.disconnect()  // abandons a connection attempt in progress
        await check.value
    }

    private func recordBattery() {
        guard let id = connectedPrinter, let seen = inbox.takeBattery() else { return }
        book.recordBattery(BatteryReading(percent: seen.percent, isLow: seen.isLow, seen: now()), for: id)
    }

    // MARK: Private

    private func send(_ request: Request) async throws -> PrintOutcome {
        switch connectedModel {
        case .mxw01:
            try await PrintJob(raster: request.raster, intensity: request.intensity, timings: timings)
                .run(on: transport, inbox: inbox)
        case .pd01:
            try await PD01Job(raster: request.raster, intensity: request.intensity, timings: timings)
                .run(on: transport, inbox: inbox)
        }
    }

    /// The model of a printer just connected to: what it calls itself, or else what was saved.
    private func model(of printer: ConnectedPrinter) throws(ConnectionError) -> PrinterModel {
        guard let name = printer.name, !name.isEmpty else { return book.printer(printer.id)?.model ?? .mxw01 }
        guard let model = PrinterModel(advertisedName: name) else { throw .unsupportedModel(name) }
        return model
    }

    /// Tries to connect, retrying while the printer is off or busy. Returns false if it gave up or was cancelled.
    private func connect(to target: PrinterID?) async -> Bool {
        for attempt in 1...maxConnectAttempts {
            connection = .connecting
            // A short first attempt, so the switch-on prompt appears quickly; then longer ones to let it wake.
            let timeout = attempt == 1 ? firstConnectTimeout : connectTimeout
            do throws(ConnectionError) {
                let printer = try await transport.connect(to: target, timeout: timeout)
                guard !Task.isCancelled else { return await stopConnecting() }
                let model: PrinterModel
                do {
                    model = try self.model(of: printer)
                } catch {
                    await transport.disconnect()
                    throw error
                }
                book.setModel(model, for: printer.id)
                if target == nil {
                    // The first printer ever used is saved without having to visit the printer list.
                    book.add(printer.id, name: "", model: model)
                }
                connectedPrinter = printer.id
                connectedModel = model
                inbox.reset()
                connection = .connected
                return true
            } catch {
                guard !Task.isCancelled else { return await stopConnecting() }
                let printerMightWake = error == .printerUnavailable || error == .printerNotFound
                guard printerMightWake, attempt < maxConnectAttempts else {
                    connection = .disconnected
                    job = .failed(.connection(error))
                    return false
                }
                job = .waitingForPrinter(attempt: attempt, of: maxConnectAttempts)
                do { try await Task.sleep(for: retryDelay) } catch { return await stopConnecting() }
            }
        }
        return false
    }

    private func stopConnecting() async -> Bool {
        await transport.disconnect()
        connection = .disconnected
        job = .idle
        return false
    }

    private func installEventHandler() async {
        guard !eventHandlerInstalled else { return }
        eventHandlerInstalled = true
        let inbox = inbox
        await transport.setEventHandler { [weak self] event in
            inbox.handle(event)
            if event == .disconnected {
                Task { @MainActor in self?.connectionLost() }
            }
        }
    }

    private func connectionLost() {
        idleTask?.cancel()
        connection = .disconnected
    }

    private func scheduleIdleDisconnect() {
        idleTask = Task { [weak self, idleTimeout] in
            try? await Task.sleep(for: idleTimeout)
            guard !Task.isCancelled else { return }
            await self?.disconnect()
        }
    }
}
