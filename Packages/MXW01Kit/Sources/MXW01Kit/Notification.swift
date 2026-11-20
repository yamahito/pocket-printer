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
public enum PrinterStatus: Equatable, Sendable {
    case ready(battery: UInt8)
    case error(PrinterProblem)
    /// A reply in a layout we don't understand yet. Some MXW01 firmware sends a 10-byte payload.
    case unrecognised([UInt8])

    public init(payload: [UInt8]) {
        guard payload.count >= 13 else { self = .unrecognised(payload); return }
        guard payload[12] != 0 else { self = .ready(battery: payload[9]); return }
        let code: UInt8 = payload.count >= 14 ? payload[13] : 0
        switch code {
        case 1, 9: self = .error(.outOfPaper)
        case 4: self = .error(.overheated)
        case 8: self = .error(.lowBattery)
        default: self = .error(.unknown(code))
        }
    }
}
