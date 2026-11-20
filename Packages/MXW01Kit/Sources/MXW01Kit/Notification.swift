/// A notification received on the printer's notify characteristic (AE02).
///
/// Frame: `22 21 <id> <unknown> <len lo> <len hi> <payload…> …` (no CRC is checked).
public struct PrinterNotification: Equatable, Sendable {
    public let id: UInt8
    public let payload: [UInt8]

    public init?(bytes: [UInt8]) {
        guard bytes.count >= 6, bytes[0] == 0x22, bytes[1] == 0x21 else { return nil }
        let length = Int(bytes[4]) | Int(bytes[5]) << 8
        guard bytes.count >= 6 + length else { return nil }
        id = bytes[2]
        payload = Array(bytes[6..<(6 + length)])
    }
}

public enum PrinterProblem: Equatable, Sendable {
    case outOfPaper
    case overheated
    case lowBattery
    case unknown(UInt8)
}

/// The decoded reply to a get-status (A1) command.
///
/// Payload layout, confirmed on a real MXW01 (PROTOCOL.md's positions count from the start of the
/// packet, so each is 6 higher): 0 state, 3 battery %, 4 temperature, 6 error flag, 7 error code.
public enum PrinterStatus: Equatable, Sendable {
    case ready(battery: UInt8)
    /// No error, but not in standby (state 0). The real printer reports 5 just after switching on.
    case busy(state: UInt8)
    case error(PrinterProblem)
    /// A reply too short to hold the error flag.
    case unrecognised([UInt8])

    public init(payload: [UInt8]) {
        guard payload.count >= 8 else { self = .unrecognised(payload); return }
        guard payload[6] != 0 else {
            self = payload[0] == 0 ? .ready(battery: payload[3]) : .busy(state: payload[0])
            return
        }
        switch payload[7] {
        case 1, 9: self = .error(.outOfPaper)
        case 4: self = .error(.overheated)
        case 8: self = .error(.lowBattery)
        case let code: self = .error(.unknown(code))
        }
    }
}
