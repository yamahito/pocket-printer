import Testing
@testable import MXW01Kit

@Suite("Dithering")
struct DitherTests {

    static func uniform(_ level: UInt8, width: Int = MonochromeImage.width, height: Int) -> GreyImage {
        GreyImage(width: width, height: height, pixels: Array(repeating: level, count: width * height))
    }

    @Test("Given threshold mode, then pixels darker than 50% grey are black and the rest are white")
    func thresholdSplitsAtHalf() {
        let grey = GreyImage(width: 4, height: 1, pixels: [0, 127, 128, 255])
        #expect(Dither.apply(.threshold, to: grey) == [true, true, false, false])
    }

    @Test("Given a mid-grey image and threshold mode, then every pixel comes out the same")
    func thresholdMidGrey() {
        let black = Dither.apply(.threshold, to: Self.uniform(100, height: 4))
        let white = Dither.apply(.threshold, to: Self.uniform(160, height: 4))
        #expect(black.allSatisfy { $0 })
        #expect(white.allSatisfy { !$0 })
    }

    @Test("Given a tiny known image, when it is dithered with Floyd–Steinberg, then it matches the hand-worked pattern")
    func floydSteinbergKnownPattern() {
        // Expected output worked out with an independent script (error shared 7/16 right,
        // 3/16 down-left, 5/16 down, 1/16 down-right; black below 128).
        let grey = GreyImage(width: 3, height: 2, pixels: [100, 100, 100,
                                                          100, 180, 40])
        #expect(Dither.apply(.floydSteinberg, to: grey) == [true, false, true,
                                                            true, false, true])
    }

    @Test("Given a 50% grey image and Floyd–Steinberg, then about half the pixels are black, with no solid rows")
    func floydSteinbergHalfGrey() {
        let height = 64
        let bits = Dither.apply(.floydSteinberg, to: Self.uniform(128, height: height))
        let blackShare = Double(bits.filter { $0 }.count) / Double(bits.count)
        #expect(abs(blackShare - 0.5) < 0.03)
        for y in 0..<height {
            let row = bits[(y * MonochromeImage.width)..<((y + 1) * MonochromeImage.width)]
            #expect(row.contains(true) && row.contains(false), "row \(y) is solid")
        }
    }

    @Test("Given pure black or pure white areas, when any style is used, then they stay solid", arguments: DitherMode.allCases)
    func pureStaysPure(mode: DitherMode) {
        // Left half black, right half white.
        var pixels = [UInt8]()
        for _ in 0..<8 { pixels += Array(repeating: 0, count: 192) + Array(repeating: 255, count: 192) }
        let bits = Dither.apply(mode, to: GreyImage(width: 384, height: 8, pixels: pixels))
        for y in 0..<8 {
            for x in 0..<384 {
                #expect(bits[y * 384 + x] == (x < 192))
            }
        }
    }

    @Test("A dithered 384-wide image becomes a monochrome image ready to print")
    func monochromeFromGrey() {
        var grey = Self.uniform(255, height: 2)
        grey[5, 1] = 0
        let image = MonochromeImage(grey, mode: .threshold)
        #expect(image.height == 2)
        #expect(image[5, 1])
        #expect(!image[5, 0])
    }
}
