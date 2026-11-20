import Testing
@testable import MXW01Kit

@Suite("Printer notifications")
struct NotificationTests {

    /// Builds an A1 status notification in the 10-byte layout the real MXW01 sends.
    static func statusPacket(flag: UInt8 = 0, errorCode: UInt8 = 0, state: UInt8 = 0, battery: UInt8 = 80) -> [UInt8] {
        var payload = [UInt8](repeating: 0, count: 10)
        payload[0] = state
        payload[3] = battery
        payload[6] = flag
        payload[7] = errorCode
        return [0x22, 0x21, 0xA1, 0x03, UInt8(payload.count), 0x00] + payload + [0x00]
    }

    @Test("A notification is split into its command ID and payload")
    func parsesFrame() throws {
        let note = try #require(PrinterNotification(bytes: [0x22, 0x21, 0xA9, 0x00, 0x01, 0x00, 0x00, 0xFF]))
        #expect(note.id == 0xA9)
        #expect(note.payload == [0x00])
    }

    @Test("Bytes without the 22 21 preamble are not a notification")
    func rejectsGarbage() {
        #expect(PrinterNotification(bytes: [0x01, 0x02, 0xA1, 0x00, 0x00, 0x00, 0xFF]) == nil)
    }

    @Test("A notification shorter than its declared length is rejected")
    func rejectsTruncated() {
        #expect(PrinterNotification(bytes: [0x22, 0x21, 0xA1, 0x00, 0x0E, 0x00, 0x00]) == nil)
    }

    @Test("Given a status reply with the OK flag, then the printer is ready and reports its battery")
    func statusReady() throws {
        let note = try #require(PrinterNotification(bytes: Self.statusPacket(battery: 77)))
        #expect(PrinterStatus(payload: note.payload) == .ready(battery: 77))
    }

    @Test("Given a status reply showing no paper, when it is decoded, then the result is out of paper",
          arguments: [UInt8(1), 9])
    func statusOutOfPaper(code: UInt8) throws {
        let note = try #require(PrinterNotification(bytes: Self.statusPacket(flag: 1, errorCode: code)))
        #expect(PrinterStatus(payload: note.payload) == .error(.outOfPaper))
    }

    @Test("Given a status reply showing overheating, when it is decoded, then the result is overheated")
    func statusOverheated() throws {
        let note = try #require(PrinterNotification(bytes: Self.statusPacket(flag: 1, errorCode: 4)))
        #expect(PrinterStatus(payload: note.payload) == .error(.overheated))
    }

    @Test("Given a status reply showing low battery, when it is decoded, then the result is low battery")
    func statusLowBattery() throws {
        let note = try #require(PrinterNotification(bytes: Self.statusPacket(flag: 1, errorCode: 8)))
        #expect(PrinterStatus(payload: note.payload) == .error(.lowBattery))
    }

    @Test("An unrecognised error code is kept so it can be reported")
    func statusUnknownError() throws {
        let note = try #require(PrinterNotification(bytes: Self.statusPacket(flag: 1, errorCode: 0x42)))
        #expect(PrinterStatus(payload: note.payload) == .error(.unknown(0x42)))
    }

    /// Recorded from a real MXW01 on 2026-11-20 with paper loaded.
    static let realShortStatus: [UInt8] = [
        0x22, 0x21, 0xA1, 0x03, 0x0A, 0x00,
        0x00, 0x00, 0x00, 0x56, 0x0D, 0x00, 0x00, 0x00, 0xB2, 0x00,
        0x00,
    ]

    @Test("The short status reply recorded from a real MXW01 parses as a 10-byte A1 payload")
    func parsesRealShortStatus() throws {
        let note = try #require(PrinterNotification(bytes: Self.realShortStatus))
        #expect(note.id == 0xA1)
        #expect(note.payload == [0x00, 0x00, 0x00, 0x56, 0x0D, 0x00, 0x00, 0x00, 0xB2, 0x00])
    }

    /// Recorded from the same printer with the paper roll removed.
    static let realNoPaperStatus: [UInt8] = [
        0x22, 0x21, 0xA1, 0x03, 0x0A, 0x00,
        0x00, 0x00, 0x00, 0x56, 0x0F, 0x00, 0x01, 0x01, 0x3F, 0x0C,
        0x00,
    ]

    /// Recorded straight after switching the printer on: state 5, and it refused a print request.
    static let realStartingUpStatus: [UInt8] = [
        0x22, 0x21, 0xA1, 0x03, 0x0A, 0x00,
        0x05, 0x00, 0x00, 0x58, 0x11, 0x00, 0x00, 0x00, 0xB5, 0x00,
        0x00,
    ]

    @Test("Given the real printer's status reply just after switching on, then it is busy, not ready")
    func realStatusStartingUp() throws {
        let note = try #require(PrinterNotification(bytes: Self.realStartingUpStatus))
        #expect(PrinterStatus(payload: note.payload) == .busy(state: 5))
    }

    @Test("Given the real printer's status reply with paper loaded, then it is ready with 86% battery")
    func realStatusReady() throws {
        let note = try #require(PrinterNotification(bytes: Self.realShortStatus))
        #expect(PrinterStatus(payload: note.payload) == .ready(battery: 86))
    }

    @Test("Given the real printer's status reply with the paper removed, then it is out of paper")
    func realStatusNoPaper() throws {
        let note = try #require(PrinterNotification(bytes: Self.realNoPaperStatus))
        #expect(PrinterStatus(payload: note.payload) == .error(.outOfPaper))
    }

    @Test("A status payload too short to hold the error flag is kept as unrecognised, not treated as an error")
    func statusUnrecognisedLayout() {
        #expect(PrinterStatus(payload: [0, 0, 0]) == .unrecognised([0, 0, 0]))
    }
}
