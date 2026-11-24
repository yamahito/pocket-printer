import Foundation
import Testing
@testable import MXW01Kit

@Suite("Preparing images")
struct ImagePreparationTests {
    typealias RGBA = TestImages.RGBA

    @Test("Given an image wider than 384 px, when it is prepared, then it is scaled to 384 px wide with its proportions kept")
    func scalesWideImagesDown() throws {
        // 768 × 100, left half black.
        let data = TestImages.make(width: 768, height: 100) { x, _ in x < 384 ? TestImages.black : TestImages.white }
        let grey = try ImagePreparation.prepare(data).grey
        #expect(grey.width == 384)
        #expect(grey.height == 50)
        #expect(grey[50, 25] < 20)
        #expect(grey[330, 25] > 235)
    }

    @Test("Given an image narrower than 384 px, when it is prepared, then it keeps its size and is centred with white on both sides, the odd pixel going right")
    func padsNarrowImages() throws {
        let data = TestImages.make(width: 101, height: 10) { _, _ in TestImages.black }
        let grey = try ImagePreparation.prepare(data).grey
        #expect(grey.width == 384)
        #expect(grey.height == 10)
        for y in 0..<10 {
            for x in 0..<384 {
                let inside = (141..<242).contains(x)
                #expect(grey[x, y] == (inside ? 0 : 255), "pixel \(x), \(y)")
            }
        }
    }

    @Test("Given a coloured image, when it is prepared, then each pixel becomes grey by standard brightness weighting")
    func greyscaleWeighting() throws {
        // Three 128-pixel bands: pure red, green and blue.
        let data = TestImages.make(width: 384, height: 4) { x, _ in
            switch x / 128 {
            case 0: RGBA(r: 255, g: 0, b: 0, a: 255)
            case 1: RGBA(r: 0, g: 255, b: 0, a: 255)
            default: RGBA(r: 0, g: 0, b: 255, a: 255)
            }
        }
        let grey = try ImagePreparation.prepare(data).grey
        let (red, green, blue) = (Int(grey[64, 2]), Int(grey[192, 2]), Int(grey[320, 2]))
        // Rec. 601 luma: 0.299 R + 0.587 G + 0.114 B.
        #expect(abs(red - 76) <= 2)
        #expect(abs(green - 150) <= 2)
        #expect(abs(blue - 29) <= 2)
    }

    @Test("Given an image with transparent areas, when it is prepared, then those areas are white")
    func transparencyIsWhite() throws {
        let data = TestImages.make(width: 384, height: 4) { x, _ in x < 192 ? TestImages.clear : TestImages.black }
        let grey = try ImagePreparation.prepare(data).grey
        #expect(grey[50, 2] == 255)
        #expect(grey[300, 2] == 0)
    }

    @Test("Given a photo whose EXIF orientation says it was taken in portrait, when it is prepared, then it comes out upright")
    func honoursExifOrientation() throws {
        // Stored as 40 × 20 with the left half black. Orientation 6 means "rotate 90° clockwise to display",
        // so upright it is 20 wide × 40 tall with the top half black.
        let data = TestImages.make(width: 40, height: 20, type: .jpeg, orientation: 6) { x, _ in
            x < 20 ? TestImages.black : TestImages.white
        }
        let grey = try ImagePreparation.prepare(data).grey
        #expect(grey.height == 40)
        let left = (384 - 20) / 2
        #expect(grey[left + 10, 5] < 40)    // top: black
        #expect(grey[left + 10, 35] > 215)  // bottom: white
    }

    @Test("Given a large photo, then it is decoded at a reduced size rather than in full", arguments: [(8000, 6000), (6000, 8000)])
    func decodesLargePhotosSmall(size: (Int, Int)) {
        let decodeSize = ImagePreparation.decodeSize(width: size.0, height: size.1)
        // A 48-megapixel photo is decoded with its longest side at most a little over what printing needs.
        #expect(decodeSize <= 520)
        #expect(decodeSize >= 384)
    }

    @Test("A photo much larger than the paper is scaled to the full width")
    func largePhotoEndToEnd() throws {
        let data = TestImages.make(width: 2000, height: 1500) { _, _ in TestImages.white }
        let prepared = try ImagePreparation.prepare(data)
        #expect(prepared.grey.width == 384)
        #expect(prepared.grey.height == 288)
        #expect(!prepared.wasShortened)
    }

    @Test("Given a very tall image, when it is prepared, then it is cut at the maximum length and marked as shortened")
    func cutsVeryTallImages() throws {
        let data = TestImages.make(width: 100, height: 9000) { _, y in y < 10 ? TestImages.black : TestImages.white }
        let prepared = try ImagePreparation.prepare(data)
        #expect(prepared.grey.height == ImagePreparation.maximumRows)
        #expect(prepared.wasShortened)
        #expect(prepared.grey[192, 5] == 0)  // the top of the image is kept
    }

    @Test("Given a file that isn't an image, when it is prepared, then it fails as unreadable")
    func rejectsNonImages() {
        #expect(throws: ImageError.unreadable) {
            try ImagePreparation.prepare(Data("not an image".utf8))
        }
    }

    @Test("Given a PDF, when it is prepared, then its first page fills the full 384 px width")
    func pdfFirstPage() throws {
        let prepared = try ImagePreparation.prepare(TestImages.pdf(width: 200, height: 100, pages: 2, blackTop: 50))
        #expect(prepared.grey.width == 384)
        #expect(prepared.grey.height == 192)
        #expect(prepared.grey[192, 20] < 20)    // top half black
        #expect(prepared.grey[192, 170] > 235)  // bottom half white
        #expect(prepared.pageCount == 2)
    }

    @Test("An image has a page count of one")
    func imagePageCount() throws {
        let prepared = try ImagePreparation.prepare(TestImages.make(width: 10, height: 10) { _, _ in TestImages.white })
        #expect(prepared.pageCount == 1)
    }

    @Test("Given a very long PDF page, then it is cut at the maximum length and marked as shortened")
    func longPDFPage() throws {
        let prepared = try ImagePreparation.prepare(TestImages.pdf(width: 100, height: 3000, pages: 1, blackTop: 10))
        #expect(prepared.grey.height == ImagePreparation.maximumRows)
        #expect(prepared.wasShortened)
        #expect(prepared.grey[192, 10] < 20)  // the top of the page is kept
    }

    // MARK: Rotating landscape pictures

    /// 800 × 400 with the top quarter black: after a clockwise turn, the right quarter is black.
    let landscape = TestImages.make(width: 800, height: 400) { _, y in y < 100 ? TestImages.black : TestImages.white }

    @Test("Given a landscape picture and Rotate is on, then it turns clockwise so its long side runs along the paper")
    func rotatesLandscape() throws {
        let grey = try ImagePreparation.prepare(landscape, rotateLandscape: true).grey
        #expect(grey.width == 384)
        #expect(grey.height == 768)
        #expect(grey[370, 384] < 20)   // the picture's top is now along the right-hand edge
        #expect(grey[20, 384] > 235)
    }

    @Test("Portrait and square pictures are never rotated", arguments: [(200, 400), (300, 300)])
    func portraitAndSquareStay(size: (width: Int, height: Int)) throws {
        let data = TestImages.make(width: size.width, height: size.height) { _, y in y < 20 ? TestImages.black : TestImages.white }
        let grey = try ImagePreparation.prepare(data, rotateLandscape: true).grey
        #expect(grey.height == size.height)
        #expect(grey[192, 5] < 20)                 // top still black
        #expect(grey[192, size.height - 5] > 235) // bottom still white
    }

    @Test("With Rotate off, a landscape picture prints as it is")
    func rotateOff() throws {
        let grey = try ImagePreparation.prepare(landscape, rotateLandscape: false).grey
        #expect(grey.height == 192)
        #expect(grey[192, 10] < 20)
    }

    @Test("Given a landscape PDF page and Rotate is on, then it is turned too")
    func rotatesLandscapePDF() throws {
        // 300 × 100 points, top 20 points black. Turned, the 100-point side fills 384 px (× 3.84).
        let pdf = TestImages.pdf(width: 300, height: 100, pages: 1, blackTop: 20)
        let grey = try ImagePreparation.prepare(pdf, rotateLandscape: true).grey
        #expect(grey.width == 384)
        #expect(grey.height == 1152)
        #expect(grey[375, 576] < 20)
        #expect(grey[100, 576] > 235)
    }

    @Test("Given a turned picture longer than 1 metre, then it is still cut there and marked as shortened")
    func rotatedStillCut() throws {
        let banner = TestImages.make(width: 9000, height: 100) { _, _ in TestImages.white }
        let prepared = try ImagePreparation.prepare(banner, rotateLandscape: true)
        #expect(prepared.grey.height == ImagePreparation.maximumRows)
        #expect(prepared.wasShortened)
    }

    // MARK: Turning by hand

    /// Where the black strip along the picture's top edge should land after each number of turns.
    @Test("Each quarter turn moves the picture's top clockwise, for images and PDFs", arguments: [0, 1, 2, 3], [false, true])
    func quarterTurns(turns: Int, isPDF: Bool) throws {
        let data = isPDF
            ? TestImages.pdf(width: 400, height: 800, pages: 1, blackTop: 100)
            : TestImages.make(width: 400, height: 800) { _, y in y < 100 ? TestImages.black : TestImages.white }
        let grey = try ImagePreparation.prepare(data, quarterTurns: turns).grey
        #expect(grey.height == (turns % 2 == 0 ? 768 : 192))
        let (midX, midY) = (192, grey.height / 2)
        let edges = [grey[midX, 5], grey[378, midY], grey[midX, grey.height - 6], grey[5, midY]]  // top, right, bottom, left
        for edge in 0..<4 {
            #expect(edge == turns ? edges[edge] < 20 : edges[edge] > 235, "edge \(edge)")
        }
    }

    @Test("Turns by hand add to the automatic landscape turn")
    func turnsAddToAutomatic() throws {
        let grey = try ImagePreparation.prepare(landscape, rotateLandscape: true, quarterTurns: 3).grey
        #expect(grey.height == 192)   // 1 + 3 turns: back to how it was
        #expect(grey[192, 10] < 20)
    }

    @Test("A turned picture that is narrow stays centred with its size kept", arguments: [1, 3])
    func narrowTurned(turns: Int) throws {
        let data = TestImages.make(width: 40, height: 100) { _, _ in TestImages.black }
        let grey = try ImagePreparation.prepare(data, quarterTurns: turns).grey
        #expect(grey.height == 40)
        #expect(grey[141, 20] > 235 && grey[142, 20] < 20 && grey[241, 20] < 20 && grey[242, 20] > 235)
    }
}
