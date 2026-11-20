import Foundation
import Observation

/// Owns the printer connection: reconnects to the remembered printer for each job, retries while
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
            case .notAnMXW01: return nil
            }
        default:
            return nil
        }
    }

    private let transport: any PrinterTransport
    private let memory: any PrinterMemory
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
    @ObservationIgnored private var lastRequest: (raster: PrintRaster, intensity: UInt8)?

    public init(
        transport: any PrinterTransport,
        memory: any PrinterMemory,
        timings: PrintTimings = .standard,
        idleTimeout: Duration = .seconds(10),
        retryDelay: Duration = .seconds(3),
        maxConnectAttempts: Int = 5,
        firstConnectTimeout: Duration = .seconds(4),
        connectTimeout: Duration = .seconds(8)
    ) {
        self.transport = transport
        self.memory = memory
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
        default: connection == .connecting
        }
    }

    public func print(_ raster: PrintRaster, intensity: UInt8) async {
        lastRequest = (raster, intensity)
        idleTask?.cancel()
        await installEventHandler()

        if connection != .connected {
            let attempt = Task { await self.connect() }
            connectTask = attempt
            let connected = await attempt.value
            connectTask = nil
            guard connected else { return }
        }

        job = .printing
        do {
            let outcome = try await PrintJob(raster: raster, intensity: intensity, timings: timings)
                .run(on: transport, inbox: inbox)
            job = .finished(outcome)
        } catch let error as PrintError {
            job = .failed(error)
            if error == .disconnected {
                connection = .disconnected
                return
            }
        } catch {
            job = .failed(.disconnected)
        }
        scheduleIdleDisconnect()
    }

    /// Prints the last job again, for Try Again.
    public func retry() async {
        guard let lastRequest else { return }
        await print(lastRequest.raster, intensity: lastRequest.intensity)
    }

    /// Stops trying to reach the printer. Does nothing once printing has started.
    public func cancelConnecting() {
        guard let connectTask else { return }
        job = .idle
        connectTask.cancel()
        // Abort an attempt that is already in progress.
        Task { await transport.disconnect() }
    }

    /// Closes the "couldn't reach" or Bluetooth dialogue.
    public func dismissPrompt() {
        guard let prompt, prompt != .switchOn else { return }
        job = .idle
    }

    /// Call when the app moves to the background, so other devices can use the printer.
    public func enteredBackground() async {
        idleTask?.cancel()
        await disconnect()
    }

    public func disconnect() async {
        guard connection != .disconnected else { return }
        await transport.disconnect()
        connection = .disconnected
    }

    // MARK: Private

    /// Tries to connect, retrying while the printer is off or busy. Returns false if it gave up or was cancelled.
    private func connect() async -> Bool {
        for attempt in 1...maxConnectAttempts {
            connection = .connecting
            // A short first attempt, so the switch-on prompt appears quickly; then longer ones to let it wake.
            let timeout = attempt == 1 ? firstConnectTimeout : connectTimeout
            do throws(ConnectionError) {
                let printer = try await transport.connect(to: memory.lastPrinter, timeout: timeout)
                guard !Task.isCancelled else { return await stopConnecting() }
                memory.lastPrinter = printer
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

/// Stores the last printer in UserDefaults.
public final class UserDefaultsPrinterMemory: PrinterMemory {
    private let defaults: UserDefaults
    private let key = "lastPrinterID"

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public var lastPrinter: PrinterID? {
        get { defaults.string(forKey: key).map(PrinterID.init) }
        set { defaults.set(newValue?.rawValue, forKey: key) }
    }
}
