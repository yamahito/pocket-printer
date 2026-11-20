import Testing
@testable import MXW01Kit

@Suite("Row packing")
struct RasterTests {

    @Test("The leftmost pixel of each group of eight is the lowest bit, and black is 1")
    func lsbIsLeftmost() {
        var image = MonochromeImage(height: 1)
        image[0, 0] = true   // leftmost pixel of byte 0
        image[15, 0] = true  // rightmost pixel of byte 1
        let raster = PrintRaster(image)
        #expect(raster.bytes[0] == 0b0000_0001)
        #expect(raster.bytes[1] == 0b1000_0000)
    }

    @Test("Each row is 48 bytes, packed top to bottom")
    func rowsAreSequential() {
        var image = MonochromeImage(height: 100)
        image[0, 1] = true  // first pixel of the second row
        let raster = PrintRaster(image)
        #expect(raster.bytes[48] == 0x01)
        #expect(raster.bytes[0..<48].allSatisfy { $0 == 0 })
    }

    @Test("Given a 20-row test pattern, when it is packed for sending, then it is padded with white to 4320 bytes")
    func padsShortImages() {
        var image = MonochromeImage(height: 20)
        for x in 0..<MonochromeImage.width { image[x, 19] = true }
        let raster = PrintRaster(image)
        #expect(raster.bytes.count == 4320)
        #expect(raster.lineCount == 90)
        #expect(raster.bytes[19 * 48] == 0xFF)
        #expect(raster.bytes[(20 * 48)...].allSatisfy { $0 == 0 })
    }

    @Test("An image taller than the minimum is not padded")
    func doesNotPadTallImages() {
        let raster = PrintRaster(MonochromeImage(height: 200))
        #expect(raster.bytes.count == 200 * 48)
        #expect(raster.lineCount == 200)
    }

    @Test("Rotating 180 degrees moves the top-left pixel to the bottom-right")
    func rotation() {
        var image = MonochromeImage(height: 3)
        image[0, 0] = true
        let rotated = image.rotated180()
        #expect(rotated[383, 2])
        #expect(!rotated[0, 0])
    }

    @Test("The test pattern is full width and not symmetric, so orientation can be checked on paper")
    func testPatternShowsOrientation() {
        let pattern = TestPattern.make()
        #expect(pattern.height >= 90)
        #expect(pattern[2, 2])                                  // solid block at top left
        #expect(!pattern[MonochromeImage.width - 3, 2])          // nothing at top right
        #expect(pattern != pattern.rotated180())
    }
}
