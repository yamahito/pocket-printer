/// A command for a PD01, all sent to AE01. See docs/PD01-protocol.md.
///
/// Frame: `51 78 <id> 00 <len lo> <len hi> <payload…> <crc8(payload)> FF`
public enum PD01Command: Equatable, Sendable {
    case state
    case quality
    /// How hot the head runs.
    case energy(UInt16)
    case mode
    case latticeStart
    case row([UInt8])
    case speed(UInt8)
    /// Feeds this many rows of paper.
    case feed(UInt16)
    case latticeEnd

    var id: UInt8 {
        switch self {
        case .state: PD01.stateID
        case .quality: 0xA4
        case .energy: 0xAF
        case .mode: 0xBE
        case .latticeStart, .latticeEnd: 0xA6
        case .row: 0xA2
        case .speed: 0xBD
        case .feed: 0xA1
        }
    }

    var payload: [UInt8] {
        switch self {
        case .state: [0x00]
        case .quality: [0x32]
        case .energy(let value), .feed(let value): [UInt8(value & 0xFF), UInt8(value >> 8)]
        case .mode: [0x01]
        case .latticeStart: [0xAA, 0x55, 0x17, 0x38, 0x44, 0x5F, 0x5F, 0x5F, 0x44, 0x38, 0x2C]
        case .latticeEnd: [0xAA, 0x55, 0x17, 0, 0, 0, 0, 0, 0, 0, 0x17]
        case .row(let bytes): bytes
        case .speed(let value): [value]
        }
    }

    public var bytes: [UInt8] {
        [0x51, 0x78, id, 0x00, UInt8(payload.count & 0xFF), UInt8(payload.count >> 8)]
            + payload + [CRC8.checksum(payload), 0xFF]
    }
}

enum PD01 {
    static let stateID: UInt8 = 0xA3
    static let flowID: UInt8 = 0xAE
    /// Bit in the flow-control flags that means "stop sending".
    static let pauseFlag: UInt8 = 0x10

    /// Rows of paper fed after the picture. 32 left the last row at the tear edge; 96 wasted about 8 mm.
    static let finalFeed: UInt16 = 64

    /// 100 is 24500, about the "dark" setting other projects use. Not yet calibrated on paper.
    static func energy(for darkness: UInt8) -> UInt16 {
        UInt16(Darkness.clamped(Int(darkness))) * 245
    }

    /// Whether a state reply says it is still working. Seen set on a real PD01 straight after a job.
    static func isBusy(_ statePayload: [UInt8]) -> Bool {
        (statePayload.first ?? 0) & 0x80 != 0
    }

    /// Whether a state reply says there's no paper. Seen set on a real PD01 with the paper taken out.
    static func hasNoPaper(_ statePayload: [UInt8]) -> Bool {
        (statePayload.first ?? 0) & 0x01 != 0
    }

    /// Why it paused, if it says. These meanings are unconfirmed, so only used once it has stopped.
    static func problem(in flags: UInt8) -> PrinterProblem? {
        if flags & 0x01 != 0 { return .outOfPaper }
        if flags & 0x04 != 0 { return .overheated }
        if flags & 0x08 != 0 { return .lowBattery }
        return nil
    }
}

/// Sends one raster to a connected PD01.
struct PD01Job: Sendable {
    let raster: PrintRaster
    let intensity: UInt8
    let timings: PrintTimings

    func run(on transport: some PrinterTransport, inbox: NotificationInbox) async throws -> PrintOutcome {
        // Nothing else is sent unless it answers, in case this is another kind of printer.
        inbox.discard(id: PD01.stateID)
        try await send(.state, on: transport)
        guard let ready = try await state(from: inbox) else { throw PrintError.noPD01Reply }
        if PD01.hasNoPaper(ready) { throw PrintError.printer(.outOfPaper) }

        let setup: [PD01Command] = [.quality, .energy(PD01.energy(for: intensity)), .mode, .latticeStart]
        for command in setup {
            try await send(command, on: transport)
            try await pause(timings.betweenSetup)
        }

        for start in stride(from: 0, to: raster.bytes.count, by: PrintRaster.bytesPerRow) {
            try await waitWhilePaused(inbox)
            let row = Array(raster.bytes[start..<min(start + PrintRaster.bytesPerRow, raster.bytes.count)])
            try await stream(PD01Command.row(row).bytes, on: transport)
            try await pause(timings.betweenChunks)
        }

        try await waitWhilePaused(inbox)
        inbox.discard(id: PD01.stateID)
        for command in [PD01Command.speed(25), .feed(PD01.finalFeed), .latticeEnd, .state] {
            try await send(command, on: transport)
            try await pause(timings.betweenSetup)
        }
        let finished = try await waitUntilNotBusy(on: transport, inbox: inbox)
        if let finished, PD01.hasNoPaper(finished) { throw PrintError.printer(.outOfPaper) }
        try await pause(timings.settle)
        return finished != nil ? .completed : .completedWithoutConfirmation
    }

    /// Keeps asking until it stops being busy, and returns its last answer.
    /// Nil if it doesn't answer or takes too long.
    private func waitUntilNotBusy(on transport: some PrinterTransport, inbox: NotificationInbox) async throws -> [UInt8]? {
        let clock = ContinuousClock()
        let deadline = clock.now + timings.completionTimeout(lines: raster.lineCount)
        while let payload = try await state(from: inbox) {
            if !PD01.isBusy(payload) { return payload }
            guard clock.now < deadline else { return nil }
            try await pause(timings.statusPollInterval)
            try await send(.state, on: transport)
        }
        return nil
    }

    /// Its answer to a state request, or nil if it doesn't give one.
    private func state(from inbox: NotificationInbox) async throws -> [UInt8]? {
        do {
            return try await inbox.next(id: PD01.stateID, timeout: timings.replyTimeout).payload
        } catch NotificationInbox.WaitError.timedOut {
            return nil
        } catch NotificationInbox.WaitError.disconnected {
            throw PrintError.disconnected
        }
    }

    private func waitWhilePaused(_ inbox: NotificationInbox) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now + timings.flowTimeout
        while inbox.flowFlags & PD01.pauseFlag != 0 {
            if inbox.isDisconnected { throw PrintError.disconnected }
            guard clock.now < deadline else {
                throw PD01.problem(in: inbox.flowFlags).map(PrintError.printer) ?? .printerBusy
            }
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    private func send(_ command: PD01Command, on transport: some PrinterTransport) async throws {
        do {
            let limit = max(1, await transport.maximumWriteLength())
            if command.bytes.count <= limit {
                try await transport.writeCommand(command.bytes)
            } else {
                try await stream(command.bytes, on: transport)
            }
        } catch { throw PrintError.disconnected }
    }

    /// The printer reads a continuous stream, so a frame may span several writes.
    private func stream(_ bytes: [UInt8], on transport: some PrinterTransport) async throws {
        let size = max(1, await transport.maximumWriteLength())
        for start in stride(from: 0, to: bytes.count, by: size) {
            do { try await transport.writeCommandStream(Array(bytes[start..<min(start + size, bytes.count)])) }
            catch { throw PrintError.disconnected }
        }
    }

    private func pause(_ duration: Duration) async throws {
        if duration > .zero { try await Task.sleep(for: duration) }
    }
}
