@testable import MXW01Kit

/// Stands in for a PD01: commands arrive as one stream on AE01, whatever the size of the writes.
actor FakePD01: PrinterTransport {
    struct Behaviour: Sendable {
        var name: String? = "PD01"
        var answersState = true
        var answersFinalState = true
        /// How many state requests after the rows get the busy reply recorded from a real PD01.
        var busyReplies = 0
        var maximumWriteLength = 245
        /// Sends this flow-control flag once the row count is reached.
        var flagAfterRow: (row: Int, flags: UInt8)?
        var resumesAfter: Duration?
        var disconnectsAfterRow: Int?
        /// Answers state requests with the replies recorded from a real PD01 with no paper.
        var hasNoPaper = false
        /// Has paper at the start but reports none at the end.
        var runsOutOfPaper = false
    }
    private var behaviour = Behaviour()
    private(set) var stream: [UInt8] = []
    private(set) var largestWrite = 0
    private(set) var isConnected = false
    private(set) var rowsWhilePaused = 0
    private var paused = false
    private var parsed = 0
    private(set) var frames: [(id: UInt8, payload: [UInt8])] = []
    private var handler: (@Sendable (TransportEvent) -> Void)?

    func update(_ change: @Sendable (inout Behaviour) -> Void) { change(&behaviour) }
    var rowCount: Int { frames.filter { $0.id == 0xA2 }.count }
    var rows: [UInt8] { frames.filter { $0.id == 0xA2 }.flatMap(\.payload) }
    var ids: [UInt8] { frames.map(\.id) }
    func payload(_ id: UInt8) -> [UInt8]? { frames.first { $0.id == id }?.payload }

    func setEventHandler(_ handler: @escaping @Sendable (TransportEvent) -> Void) { self.handler = handler }
    func connect(to printer: PrinterID?, timeout: Duration) async throws(ConnectionError) -> ConnectedPrinter {
        isConnected = true
        return ConnectedPrinter(id: printer ?? PrinterID("fake-pd01"), name: behaviour.name)
    }
    func findPrinters(for duration: Duration) async throws(ConnectionError) -> [DiscoveredPrinter] { [] }
    func writeCommand(_ bytes: [UInt8]) async throws(TransportError) { try receive(bytes) }
    func writeCommandStream(_ bytes: [UInt8]) async throws(TransportError) { try receive(bytes) }
    func writeData(_ bytes: [UInt8]) async throws(TransportError) { Issue.unexpectedData() }
    func maximumWriteLength() async -> Int { behaviour.maximumWriteLength }
    func disconnect() async { isConnected = false }

    private func receive(_ bytes: [UInt8]) throws(TransportError) {
        guard isConnected else { throw .disconnected }
        stream += bytes
        largestWrite = max(largestWrite, bytes.count)
        while stream.count >= parsed + 6 {
            let length = Int(stream[parsed + 4]) | Int(stream[parsed + 5]) << 8
            guard stream.count >= parsed + length + 8 else { return }
            frames.append((stream[parsed + 2], Array(stream[(parsed + 6)..<(parsed + 6 + length)])))
            parsed += length + 8
            respond(to: frames.last!.id)
        }
    }

    private func respond(to id: UInt8) {
        switch id {
        case 0xA3:
            let isFinal = rowCount > 0
            if isFinal ? behaviour.answersFinalState : behaviour.answersState {
                let busy = isFinal && behaviour.busyReplies > 0
                if busy { behaviour.busyReplies -= 1 }
                // Both recorded on 2026-11-25.
                if behaviour.hasNoPaper || (isFinal && behaviour.runsOutOfPaper) {
                    // Recorded on 2026-11-27 with the paper taken out: before a job, then at its end.
                    notify(0xA3, isFinal ? [0x11, 0x03, 0xE1] : [0x01, 0x03, 0xE1])
                } else {
                    notify(0xA3, busy ? [0x80, 0x01, 0x00] : [0x00, 0x00, 0xD7])
                }
            }
        case 0xA2:
            if paused { rowsWhilePaused += 1 }
            if rowCount == behaviour.disconnectsAfterRow {
                isConnected = false
                handler?(.disconnected)
            }
            if let flag = behaviour.flagAfterRow, rowCount == flag.row {
                paused = flag.flags & 0x10 != 0
                notify(0xAE, [flag.flags])
                if let delay = behaviour.resumesAfter {
                    Task {
                        try? await Task.sleep(for: delay)
                        self.resume()
                    }
                }
            }
        default: break
        }
    }

    private func resume() {
        paused = false
        notify(0xAE, [0x00])
    }

    private func notify(_ id: UInt8, _ payload: [UInt8]) {
        handler?(.notification([0x51, 0x78, id, 0x01, UInt8(payload.count), 0x00] + payload + [CRC8.checksum(payload), 0xFF]))
    }
}

private enum Issue {
    static func unexpectedData() { preconditionFailure("A PD01 takes nothing on AE03") }
}
