import Foundation
@testable import MXW01Kit

/// Stands in for a real MXW01 over Bluetooth. Replies the way the protocol notes describe,
/// and records everything written to it.
actor FakePrinter: PrinterTransport {
    enum Write: Equatable {
        case command([UInt8])
        case data([UInt8])
    }

    struct Behaviour: Sendable {
        var connectResults: [Result<PrinterID, ConnectionError>] = []
        var statusReply: [UInt8] = NotificationTests.statusPacket()
        /// Sent, in order, before falling back to `statusReply`.
        var queuedStatusReplies: [[UInt8]] = []
        var printRequestReply: UInt8 = 0x00
        var repliesToStatus = true
        var sendsPrintComplete = true
        var disconnectsAfterDataChunks: Int?
        var maximumWriteLength = 512
        /// Makes each image data write take this long, to observe a job mid-send.
        var dataWriteDelay: Duration?
        var nearby: [DiscoveredPrinter] = []
        var name: String? = "MXW01"
        /// Says the link was lost part-way, while really still holding it.
        var claimsDisconnectedAfterDataChunks: Int?
        var findError: ConnectionError?
        var findDelay: Duration?
        /// Makes connecting take this long; a disconnect meanwhile abandons it, as on the real transport.
        var connectDelay: Duration?
    }
    private var behaviour = Behaviour()

    // Recordings
    private(set) var writes: [Write] = []
    private(set) var connectRequests: [PrinterID?] = []
    private(set) var connectTimeouts: [Duration] = []
    private(set) var disconnectCount = 0
    private(set) var isConnected = false
    private var disconnectCalls = 0

    private var handler: (@Sendable (TransportEvent) -> Void)?

    func update(_ change: @Sendable (inout Behaviour) -> Void) { change(&behaviour) }

    var commandIDs: [UInt8] {
        writes.compactMap { if case .command(let bytes) = $0 { bytes[2] } else { nil } }
    }

    var dataSent: [UInt8] {
        writes.flatMap { write -> [UInt8] in
            if case .data(let bytes) = write { return bytes }
            return []
        }
    }

    var dataWrites: [[UInt8]] {
        writes.compactMap { if case .data(let bytes) = $0 { bytes } else { nil } }
    }

    // MARK: PrinterTransport

    func setEventHandler(_ handler: @escaping @Sendable (TransportEvent) -> Void) {
        self.handler = handler
    }

    func connect(to printer: PrinterID?, timeout: Duration) async throws(ConnectionError) -> ConnectedPrinter {
        connectRequests.append(printer)
        connectTimeouts.append(timeout)
        if let delay = behaviour.connectDelay {
            let abandoned = disconnectCalls
            try? await Task.sleep(for: delay)
            if disconnectCalls != abandoned { throw .printerUnavailable }
        }
        let result = behaviour.connectResults.isEmpty
            ? .success(printer ?? PrinterID("fake-printer"))
            : behaviour.connectResults.removeFirst()
        let id = try result.get()
        isConnected = true
        return ConnectedPrinter(id: id, name: behaviour.name)
    }

    func findPrinters(for duration: Duration) async throws(ConnectionError) -> [DiscoveredPrinter] {
        if let delay = behaviour.findDelay { try? await Task.sleep(for: delay) }
        if let error = behaviour.findError { throw error }
        return behaviour.nearby.sorted { ($0.signal ?? -999) > ($1.signal ?? -999) }
    }

    func writeCommand(_ bytes: [UInt8]) throws(TransportError) {
        guard isConnected else { throw .disconnected }
        writes.append(.command(bytes))
        switch bytes[2] {
        case CommandID.getStatus.rawValue where behaviour.repliesToStatus:
            notify(behaviour.queuedStatusReplies.isEmpty ? behaviour.statusReply : behaviour.queuedStatusReplies.removeFirst())
        case CommandID.printRequest.rawValue:
            notify([0x22, 0x21, 0xA9, 0x00, 0x01, 0x00, behaviour.printRequestReply, 0xFF])
        case CommandID.flush.rawValue where behaviour.sendsPrintComplete:
            notify([0x22, 0x21, 0xAA, 0x00, 0x01, 0x00, 0x00, 0xFF])
        default:
            break
        }
    }

    func writeCommandStream(_ bytes: [UInt8]) throws(TransportError) { try writeCommand(bytes) }

    func writeData(_ bytes: [UInt8]) async throws(TransportError) {
        if let delay = behaviour.dataWriteDelay { try? await Task.sleep(for: delay) }
        guard isConnected else { throw .disconnected }
        writes.append(.data(bytes))
        if let limit = behaviour.claimsDisconnectedAfterDataChunks, dataWrites.count >= limit {
            handler?(.disconnected)
            throw .disconnected
        }
        if let limit = behaviour.disconnectsAfterDataChunks, dataWrites.count >= limit {
            isConnected = false
            handler?(.disconnected)
        }
    }

    func maximumWriteLength() -> Int { behaviour.maximumWriteLength }

    func disconnect() {
        disconnectCalls += 1
        if isConnected { disconnectCount += 1 }
        isConnected = false
    }

    private func notify(_ bytes: [UInt8]) {
        handler?(.notification(bytes))
    }
}

extension PrinterBook {
    /// A book of its own, kept apart from every other test's.
    static func forTests() -> PrinterBook {
        PrinterBook(defaults: UserDefaults(suiteName: "test.\(UUID().uuidString)")!)
    }
}
