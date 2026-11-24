import Testing
@testable import MXW01Kit

@Suite("Greyscale row packing")
struct GreyscaleRasterTests {

    @Test("Given a row of shades, when it is packed, then the left pixel of each pair is the high half, and black is 15")
    func leftPixelIsHighHalf() {
        var image = ShadeImage(height: 1)
        image[0, 0] = 15
        image[3, 0] = 4
        image[382, 0] = 10
        image[383, 0] = 1
        let raster = PrintRaster(image)
        #expect(raster.mode == .greyscale)
        #expect(Array(raster.bytes[0..<2]) == [0xF0, 0x04])
        #expect(raster.bytes[191] == 0xA1)
    }

    @Test("Each greyscale row is 192 bytes, packed top to bottom")
    func rowsAreSequential() {
        var image = ShadeImage(height: 100)
        image[1, 1] = 7
        let raster = PrintRaster(image)
        #expect(raster.bytes.count == 19200)
        #expect(raster.lineCount == 100)
        #expect(raster.bytes[192] == 0x07)
    }

    @Test("Given a greyscale image under 90 rows, when it is packed, then it is padded with white to 90 rows and the line count includes the padding")
    func padding() {
        var image = ShadeImage(height: 20)
        for x in 0..<ShadeImage.width { image[x, 19] = 15 }
        let raster = PrintRaster(image)
        #expect(raster.bytes.count == 90 * 192)
        #expect(raster.lineCount == 90)
        #expect(raster.bytes[19 * 192] == 0xFF)
        #expect(raster.bytes[(20 * 192)...].allSatisfy { $0 == 0 })
    }

    @Test("Greys go to the nearest of 16 shades, with pure black and white kept", arguments: [
        (UInt8(0), UInt8(15)), (255, 0), (8, 15), (9, 14), (246, 1), (247, 0), (136, 7),
    ])
    func nearestShade(example: (grey: UInt8, shade: UInt8)) {
        #expect(ShadeImage.nearestShade(to: example.grey) == example.shade)
    }
}

@Suite("Greyscale test strip")
struct GreyscaleStripTests {
    let strip = GreyscaleStrip.make()
    typealias Strip = GreyscaleStrip

    func row(_ y: Int, _ xs: Range<Int>) -> [UInt8] { xs.map { strip[$0, y] } }

    @Test("It has 16 bars of one shade each, from white to black")
    func bars() {
        for y in Strip.bars {
            for x in 0..<ShadeImage.width { #expect(strip[x, y] == UInt8(x / 24)) }
        }
    }

    @Test("Each bar has a label beneath it, in solid black")
    func labels() {
        for bar in 0..<16 {
            let pixels = Strip.labels.flatMap { row($0, (bar * 24)..<(bar * 24 + 24)) }
            #expect(pixels.contains(15))
            #expect(pixels.allSatisfy { $0 == 0 || $0 == 15 })
        }
    }

    @Test("The gradient gets steadily darker, using dithering between shades rather than bars")
    func gradient() {
        func mean(_ xs: Range<Int>) -> Double {
            let pixels = Strip.gradient.flatMap { row($0, xs) }
            return Double(pixels.reduce(0) { $0 + Int($1) }) / Double(pixels.count)
        }
        let means = (0..<24).map { mean(($0 * 16)..<($0 * 16 + 16)) }
        #expect(zip(means, means.dropFirst()).allSatisfy { $0 < $1 })
        // Half way between two bars' shades, both appear.
        #expect(Set(Strip.gradient.flatMap { row($0, 140..<141) }).count > 1)
    }

    @Test("Given pixel pairs were swapped, then the lines that cross a pair would no longer match those within one")
    func linesShowSwappedPairs() {
        let y = Strip.lines.lowerBound
        func swapped(_ x: Int) -> UInt8 { strip[x ^ 1, y] }
        func widths(_ xs: Range<Int>, _ pixel: (Int) -> UInt8) -> Set<Int> {
            var found = Set<Int>(), run = 0
            for x in xs { if pixel(x) == 15 { run += 1 } else if run > 0 { found.insert(run); run = 0 } }
            return found
        }
        #expect(widths(0..<128) { strip[$0, y] } == [1])
        #expect(widths(128..<256) { strip[$0, y] } == [2])
        #expect(widths(256..<384) { strip[$0, y] } == [2])
        #expect(widths(128..<256, swapped) == [2])
        #expect(widths(256..<384, swapped) == [1])
    }

    @Test("The same text appears in shades and in plain black and white")
    func text() {
        let grey = Strip.greyText.map { row($0, 0..<384) }
        let plain = Strip.plainText.map { row($0, 0..<384) }
        #expect(Set(grey.joined()).count > 4)
        #expect(Set(plain.joined()) == [0, 15])
        #expect(grey.map { $0.map { $0 >= 8 } } == plain.map { $0.map { $0 == 15 } })
    }
}
