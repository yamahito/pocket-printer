/// CRC-8 with polynomial 0x07, initial value 0, no reflection (the "SMBus" variant).
/// The reference implementation labels it Dallas/Maxim, but its table is this one.
public enum CRC8 {
    public static func checksum(_ bytes: some Sequence<UInt8>) -> UInt8 {
        var crc: UInt8 = 0
        for byte in bytes {
            crc ^= byte
            for _ in 0..<8 {
                crc = crc & 0x80 != 0 ? (crc << 1) ^ 0x07 : crc << 1
            }
        }
        return crc
    }
}

/// Command IDs used on the control (AE01) and notify (AE02) characteristics.
public enum CommandID: UInt8, Sendable {
    case getStatus = 0xA1
    case setIntensity = 0xA2
    case printRequest = 0xA9
    case printComplete = 0xAA
    case flush = 0xAD
}

/// How pixels are sent, as named in the print request.
public enum PrintMode: UInt8, Sendable {
    /// 1 bit per pixel. The reference code uses 0x00; PROTOCOL.md's table says 0x01.
    case monochrome = 0x00
    /// 4 bits per pixel, from CatPrinterBLE.
    case greyscale = 0x02

    public var bytesPerRow: Int {
        switch self {
        case .monochrome: MonochromeImage.width / 8
        case .greyscale: MonochromeImage.width / 2
        }
    }

    /// The most to send in one write. A greyscale row is too long for the real printer's
    /// 182-byte limit, so it goes as two equal halves.
    var bytesPerWrite: Int {
        switch self {
        case .monochrome: bytesPerRow
        case .greyscale: bytesPerRow / 2
        }
    }
}

/// A command sent to the printer's control characteristic (AE01).
///
/// Frame: `22 21 <id> 00 <len lo> <len hi> <payload…> <crc8(payload)> FF`
public enum Command: Equatable, Sendable {
    case setIntensity(UInt8)
    case getStatus
    case printRequest(lineCount: UInt16, mode: PrintMode = .monochrome)
    case flush

    public var id: CommandID {
        switch self {
        case .setIntensity: .setIntensity
        case .getStatus: .getStatus
        case .printRequest: .printRequest
        case .flush: .flush
        }
    }

    public var payload: [UInt8] {
        switch self {
        case .setIntensity(let level): [level]
        case .getStatus, .flush: [0x00]
        case .printRequest(let lines, let mode): [UInt8(lines & 0xFF), UInt8(lines >> 8), 0x30, mode.rawValue]
        }
    }

    public var bytes: [UInt8] {
        let length = UInt16(payload.count)
        return [0x22, 0x21, id.rawValue, 0x00, UInt8(length & 0xFF), UInt8(length >> 8)]
            + payload + [CRC8.checksum(payload), 0xFF]
    }
}
