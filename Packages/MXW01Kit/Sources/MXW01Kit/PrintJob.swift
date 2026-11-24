public struct PrintTimings: Sendable {
    public var afterIntensity: Duration
    public var betweenChunks: Duration
    public var afterFlush: Duration
    public var replyTimeout: Duration
    public var completionBaseTimeout: Duration
    public var completionLinesPerSecond: Double
    public var statusPollInterval: Duration
    public var readyTimeout: Duration

    /// Values from the reference implementation.
    public static let standard = PrintTimings(
        afterIntensity: .milliseconds(100), betweenChunks: .milliseconds(15), afterFlush: .milliseconds(100),
        replyTimeout: .seconds(7), completionBaseTimeout: .seconds(15), completionLinesPerSecond: 15,
        statusPollInterval: .milliseconds(500), readyTimeout: .seconds(10))

    /// No pacing and short timeouts, for tests.
    static let fast = PrintTimings(
        afterIntensity: .zero, betweenChunks: .zero, afterFlush: .zero,
        replyTimeout: .milliseconds(200), completionBaseTimeout: .milliseconds(200), completionLinesPerSecond: 1_000_000,
        statusPollInterval: .milliseconds(1), readyTimeout: .milliseconds(100))

    func completionTimeout(lines: Int) -> Duration {
        completionBaseTimeout + .seconds(Double(lines) / completionLinesPerSecond)
    }
}

public enum PrintOutcome: Equatable, Sendable {
    case completed
    /// Everything was sent but the printer never said it had finished.
    case completedWithoutConfirmation
}

public enum PrintError: Error, Equatable, Sendable {
    case connection(ConnectionError)
    case printer(PrinterProblem)
    case noReply(CommandID)
    case printRequestRejected(UInt8)
    case printerBusy
    case disconnected

    public var message: String {
        switch self {
        case .connection(.bluetoothOff): "Bluetooth is off. Turn it on in Control Centre."
        case .connection(.bluetoothUnauthorized): "Bluetooth permission is off. Allow it in Settings › Pocket Printer."
        case .connection(.bluetoothUnsupported): "This device doesn't support Bluetooth LE."
        case .connection(.printerNotFound): "No MXW01 printer found. Check it is switched on, nearby, and not connected to another device."
        case .connection(.notAnMXW01): "Connected, but the device doesn't look like an MXW01 printer."
        case .connection(.printerUnavailable): "Printer not available. It may be switched off or in use by another device."
        case .printer(.outOfPaper): "Out of paper."
        case .printer(.overheated): "The printer is too hot. Let it cool down and try again."
        case .printer(.lowBattery): "The printer's battery is too low. Charge it and try again."
        case .printer(.unknown(let code)): "The printer reported error code \(code)."
        case .noReply(let command): "The printer didn't reply (command \(String(command.rawValue, radix: 16, uppercase: true)))."
        case .printRequestRejected: "The printer wasn't ready for the job. Try again in a moment."
        case .printerBusy: "The printer is busy or still starting up. Try again in a moment."
        case .disconnected: "The printer disconnected during the job."
        }
    }
}

/// Sends one raster to a connected printer, following the MXW01 print sequence.
public struct PrintJob: Sendable {
    public let raster: PrintRaster
    public let intensity: UInt8
    public let timings: PrintTimings

    public init(raster: PrintRaster, intensity: UInt8, timings: PrintTimings = .standard) {
        self.raster = raster
        self.intensity = intensity
        self.timings = timings
    }

    public func run(on transport: some PrinterTransport, inbox: NotificationInbox) async throws -> PrintOutcome {
        try await send(.setIntensity(Darkness.clamped(Int(intensity))), on: transport)
        try await pause(timings.afterIntensity)

        // Wait for standby: straight after switching on, the printer refuses jobs for a moment.
        let clock = ContinuousClock()
        let deadline = clock.now + timings.readyTimeout
        waitForStandby: while true {
            let status = try await request(.getStatus, on: transport, inbox: inbox)
            switch PrinterStatus(payload: status.payload) {
            case .ready, .unrecognised:
                break waitForStandby // Like the reference code, carry on if we can't read the layout.
            case .error(let problem):
                throw PrintError.printer(problem)
            case .busy:
                guard clock.now < deadline else { throw PrintError.printerBusy }
                try await pause(timings.statusPollInterval)
            }
        }

        let reply = try await request(.printRequest(lineCount: UInt16(raster.lineCount), mode: raster.mode), on: transport, inbox: inbox)
        let code = reply.payload.first ?? 0xFF
        guard code == 0 else { throw PrintError.printRequestRejected(code) }

        inbox.discard(.printComplete)
        // One row per write (half a row in greyscale), or smaller pieces if the Bluetooth link can't take that much.
        let chunkSize = max(1, min(raster.mode.bytesPerWrite, await transport.maximumWriteLength()))
        for start in stride(from: 0, to: raster.bytes.count, by: chunkSize) {
            let end = min(start + chunkSize, raster.bytes.count)
            do { try await transport.writeData(Array(raster.bytes[start..<end])) }
            catch { throw PrintError.disconnected }
            try await pause(timings.betweenChunks)
        }

        try await send(.flush, on: transport)
        try await pause(timings.afterFlush)

        do {
            _ = try await inbox.next(.printComplete, timeout: timings.completionTimeout(lines: raster.lineCount))
            return .completed
        } catch NotificationInbox.WaitError.timedOut {
            return .completedWithoutConfirmation
        } catch NotificationInbox.WaitError.disconnected {
            throw PrintError.disconnected
        }
    }

    private func send(_ command: Command, on transport: some PrinterTransport) async throws {
        do { try await transport.writeCommand(command.bytes) }
        catch { throw PrintError.disconnected }
    }

    private func request(_ command: Command, on transport: some PrinterTransport, inbox: NotificationInbox) async throws -> PrinterNotification {
        inbox.discard(command.id)
        try await send(command, on: transport)
        do {
            return try await inbox.next(command.id, timeout: timings.replyTimeout)
        } catch NotificationInbox.WaitError.disconnected {
            throw PrintError.disconnected
        } catch NotificationInbox.WaitError.timedOut {
            throw PrintError.noReply(command.id)
        }
    }

    private func pause(_ duration: Duration) async throws {
        if duration > .zero { try await Task.sleep(for: duration) }
    }
}
