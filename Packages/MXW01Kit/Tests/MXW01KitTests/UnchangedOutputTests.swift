import Testing
@testable import MXW01Kit

/// Checksums recorded from the app before Atkinson, Bayer, brightness and contrast were added (commit 38b28b3).
@Suite("Photo and Text output is unchanged")
struct UnchangedOutputTests {
    /// Gradients with repeatable noise: every grey, and every edge of the paper.
    static let picture: GreyImage = {
        var seed: UInt32 = 1
        let pixels = (0..<384 * 200).map { i -> UInt8 in
            seed = seed &* 1_664_525 &+ 1_013_904_223
            let noise = Int(seed >> 24) / 4 - 32
            return UInt8(min(255, max(0, (i % 384) * 255 / 383 + i / 384 / 4 - 25 + noise)))
        }
        return GreyImage(width: 384, height: 200, pixels: pixels)
    }()

    static func checksum(_ bytes: [UInt8]) -> UInt64 {
        bytes.reduce(0xcbf2_9ce4_8422_2325) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
    }

    @Test("Given a picture with brightness and contrast at 0, when it is prepared in Photo or Text, then every byte sent matches the earlier version",
          arguments: [(DitherMode.floydSteinberg, UInt64(4_070_310_622_144_475_398)), (.threshold, 1_911_352_951_876_066_421)])
    func bytesAreUnchanged(mode: DitherMode, expected: UInt64) {
        #expect(Self.checksum(PrintRaster(MonochromeImage(Self.picture, mode: mode)).bytes) == expected)
    }
}
