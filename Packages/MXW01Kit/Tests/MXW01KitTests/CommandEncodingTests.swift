import Testing
@testable import MXW01Kit

@Suite("Command encoding")
struct CommandEncodingTests {

    @Test("CRC-8 matches the standard check value for \"123456789\"")
    func crcCheckValue() {
        #expect(CRC8.checksum(Array("123456789".utf8)) == 0xF4)
    }

    @Test("CRC-8 of a single zero byte is zero")
    func crcOfZero() {
        #expect(CRC8.checksum([0x00]) == 0x00)
    }

    @Test("Given an intensity of 0x5D, when the set-intensity command is encoded, then the bytes are 22 21 A2 00 01 00 5D 94 FF")
    func setIntensity() {
        #expect(Command.setIntensity(0x5D).bytes == [0x22, 0x21, 0xA2, 0x00, 0x01, 0x00, 0x5D, 0x94, 0xFF])
    }

    @Test("Given a get-status request, when it is encoded, then the bytes are 22 21 A1 00 01 00 00 00 FF")
    func getStatus() {
        #expect(Command.getStatus.bytes == [0x22, 0x21, 0xA1, 0x00, 0x01, 0x00, 0x00, 0x00, 0xFF])
    }

    @Test("Given a flush request, when it is encoded, then the bytes are 22 21 AD 00 01 00 00 00 FF")
    func flush() {
        #expect(Command.flush.bytes == [0x22, 0x21, 0xAD, 0x00, 0x01, 0x00, 0x00, 0x00, 0xFF])
    }

    @Test("Given a 100-row image, when the print request is encoded, then the payload is 64 00 30 00")
    func printRequest100Rows() {
        #expect(Command.printRequest(lineCount: 100).bytes
                == [0x22, 0x21, 0xA9, 0x00, 0x04, 0x00, 0x64, 0x00, 0x30, 0x00, 0xF4, 0xFF])
    }

    @Test("Given a 300-row image, when the print request is encoded, then the line count is little-endian")
    func printRequestLittleEndian() {
        let bytes = Command.printRequest(lineCount: 300).bytes
        #expect(Array(bytes[6...7]) == [0x2C, 0x01])
    }

    @Test("Given a 100-row greyscale image, when the print request is encoded, then the payload is 64 00 30 02")
    func printRequestGreyscale() {
        let bytes = Command.printRequest(lineCount: 100, mode: .greyscale).bytes
        #expect(Array(bytes[6...9]) == [0x64, 0x00, 0x30, 0x02])
    }
}
