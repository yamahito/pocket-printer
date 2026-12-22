import Foundation
import Testing
@testable import MXW01Kit

@Suite("More 1-bit styles")
struct StyleTests {
    static func blackShare(_ level: UInt8, _ mode: DitherMode) -> Double {
        let bits = Dither.apply(mode, to: DitherTests.uniform(level, height: 64))
        return Double(bits.filter { $0 }.count) / Double(bits.count)
    }

    @Test("Given a chosen picture, when I open Style, then I can pick Photo, Crisp, Pattern or Text, in that order")
    func stylesInOrder() {
        #expect(DitherMode.allCases.map(\.label) == [
            "Photo (Floyd–Steinberg)", "Crisp (Atkinson)", "Pattern (Bayer)", "Text (threshold)",
        ])
    }

    @Test("Given a small known picture, when it is dithered with Atkinson, then it matches the hand-worked pattern")
    func atkinsonKnownPattern() {
        // Worked out with an independent script in exact fractions.
        let grey = GreyImage(width: 4, height: 3, pixels: [100, 100, 100, 60,
                                                          200, 90, 150, 180,
                                                          30, 120, 220, 128])
        #expect(Dither.apply(.atkinson, to: grey) == [true, true, true, true,
                                                      false, false, false, false,
                                                      true, true, false, false])
    }

    @Test("Given a small known picture, when it is dithered with Bayer, then it matches the hand-worked pattern")
    func bayerKnownPattern() {
        // The first two rows of the standard 8 by 8 matrix, compared with a 25% dark grey:
        // places numbered above 15 print black.
        let grey = GreyImage(width: 8, height: 2, pixels: Array(repeating: 64, count: 16))
        let matrix = [0, 32, 8, 40, 2, 34, 10, 42,
                      48, 16, 56, 24, 50, 18, 58, 26]
        #expect(Dither.apply(.bayer, to: grey) == matrix.map { $0 > 15 })
    }

    @Test("Given a light grey and a dark grey, when Atkinson is used, then the light has fewer dots and the dark more than Photo gives")
    func atkinsonIsCrisper() {
        #expect(Self.blackShare(225, .atkinson) < Self.blackShare(225, .floydSteinberg))
        #expect(Self.blackShare(40, .atkinson) > Self.blackShare(40, .floydSteinberg))
    }

    @Test("Given a flat grey, when Bayer is used, then the same 8 by 8 pattern repeats and the share of black dots matches the grey",
          arguments: [UInt8(16), 64, 100, 128, 192, 240])
    func bayerRepeats(level: UInt8) {
        let bits = Dither.apply(.bayer, to: DitherTests.uniform(level, height: 64))
        for y in 0..<64 { for x in 0..<384 { #expect(bits[y * 384 + x] == bits[(y % 8) * 384 + x % 8]) } }
        #expect(abs(Self.blackShare(level, .bayer) - (1 - Double(level) / 255)) < 0.02)
    }

    @Test("Given I pick a new style in the app or share sheet, when I next open either, then it is still selected",
          arguments: [DitherMode.atkinson, .bayer])
    @MainActor func styleIsKept(mode: DitherMode) {
        let suite = "test.\(UUID().uuidString)"
        SharedSettings(defaults: UserDefaults(suiteName: suite)!).ditherMode = mode
        #expect(SharedSettings(defaults: UserDefaults(suiteName: suite)!).ditherMode == mode)
    }
}
