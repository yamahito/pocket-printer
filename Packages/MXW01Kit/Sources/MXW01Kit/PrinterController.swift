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

    public private(set) var connection: Connection = .disconnected
    public private(set) var job: Job = .idle

    private let transport: any PrinterTransport
    private let memory: any PrinterMemory
    private let timings: PrintTimings
    private let idleTimeout: Duration
    private let retryDelay: Duration
    private let maxConnectAttempts: Int
    private let inbox = NotificationInbox()
    private var eventHandlerInstalled = false
    @ObservationIgnored private var idleTask: Task<Void, Never>?

    public init(
        transport: any PrinterTransport,
        memory: any PrinterMemory,
        timings: PrintTimings = .standard,
        idleTimeout: Duration = .seconds(10),
        retryDelay: Duration = .seconds(3),
        maxConnectAttempts: Int = 5
    ) {
        self.transport = transport
        self.memory = memory
        self.timings = timings
        self.idleTimeout = idleTimeout
        self.retryDelay = retryDelay
        self.maxConnectAttempts = maxConnectAttempts
    }

    public var isBusy: Bool {
        switch job {
        case .printing, .waitingForPrinter: true
        default: connection == .connecting
        }
    }

    public func print(_ raster: PrintRaster, intensity: UInt8) async {
        idleTask?.cancel()
        await installEventHandler()

        if connection != .connected {
            guard await connect() else { return }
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

    private func connect() async -> Bool {
        for attempt in 1...maxConnectAttempts {
            connection = .connecting
            do throws(ConnectionError) {
                let printer = try await transport.connect(to: memory.lastPrinter)
                memory.lastPrinter = printer
                inbox.reset()
                connection = .connected
                return true
            } catch .printerUnavailable where attempt < maxConnectAttempts {
                job = .waitingForPrinter(attempt: attempt, of: maxConnectAttempts)
                try? await Task.sleep(for: retryDelay)
            } catch {
                connection = .disconnected
                job = .failed(.connection(error))
                return false
            }
        }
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
