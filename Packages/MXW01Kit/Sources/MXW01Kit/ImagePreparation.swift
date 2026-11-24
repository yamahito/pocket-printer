import CoreGraphics
import Foundation
import ImageIO

public enum ImageError: Error, Equatable, Sendable {
    case unreadable

    public var message: String {
        switch self {
        case .unreadable: "Pocket Printer can't read that file as an image."
        }
    }
}

/// An image ready to dither: exactly 384 pixels wide, greyscale, upright.
public struct PreparedImage: Equatable, Sendable {
    public let grey: GreyImage
    /// The image was longer than `ImagePreparation.maximumRows` and has been cut.
    public let wasShortened: Bool
    /// For a PDF, how many pages it has (only the first is prepared). 1 for an image.
    public var pageCount: Int = 1
}

/// Turns an image file into a 384-wide greyscale image.
///
/// With `rotateLandscape`, a picture wider than it is tall is first turned a quarter turn clockwise
/// (its top runs along the right-hand edge of the paper), so it prints larger along the roll.
/// `quarterTurns` adds further clockwise turns chosen by hand.
/// Wider images are scaled down to 384 pixels; narrower ones keep their size and are centred on white.
/// Large photos are decoded at a reduced size, so the full-resolution image is never held in memory.
public enum ImagePreparation {
    /// About one metre of paper at 8 dots per millimetre.
    public static let maximumRows = 8000
    static let width = MonochromeImage.width

    public static func prepare(_ data: Data, rotateLandscape: Bool = false, quarterTurns: Int = 0) throws(ImageError) -> PreparedImage {
        if data.starts(with: Array("%PDF".utf8)) {
            return try preparePDF(data, rotateLandscape: rotateLandscape, quarterTurns: quarterTurns)
        }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              var sourceWidth = properties[kCGImagePropertyPixelWidth] as? Int,
              var sourceHeight = properties[kCGImagePropertyPixelHeight] as? Int,
              sourceWidth > 0, sourceHeight > 0
        else { throw .unreadable }

        // EXIF orientations 5–8 are rotated a quarter turn, so width and height swap when upright.
        if let orientation = properties[kCGImagePropertyOrientation] as? Int, orientation >= 5 {
            swap(&sourceWidth, &sourceHeight)
        }

        let turns = totalTurns(landscape: sourceWidth > sourceHeight, rotateLandscape: rotateLandscape, quarterTurns)
        let sideways = turns % 2 == 1
        // The picture's size as it will lie on the paper.
        let (printWidth, printHeight) = sideways ? (sourceHeight, sourceWidth) : (sourceWidth, sourceHeight)

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: decodeSize(width: printWidth, height: printHeight),
        ]
        guard let decoded = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw .unreadable
        }

        let drawWidth = min(printWidth, width)
        let fullHeight = max(1, Int((Double(printHeight) * Double(drawWidth) / Double(printWidth)).rounded()))
        let rows = min(fullHeight, maximumRows)
        let left = (width - drawWidth) / 2
        let grey = renderCanvas(rows: rows) { context in
            context.interpolationQuality = .high
            // CoreGraphics counts y from the bottom; put the picture's box at the top of the canvas.
            context.translateBy(x: CGFloat(left), y: CGFloat(rows - fullHeight))
            let box = CGSize(width: drawWidth, height: fullHeight)
            turnClockwise(context, box: box, turns: turns)
            let upright = sideways ? CGSize(width: box.height, height: box.width) : box
            context.draw(decoded, in: CGRect(origin: .zero, size: upright))
        }
        return PreparedImage(grey: grey, wasShortened: fullHeight > maximumRows)
    }

    /// The automatic landscape turn plus any turns by hand, as 0–3 clockwise quarter turns.
    private static func totalTurns(landscape: Bool, rotateLandscape: Bool, _ quarterTurns: Int) -> Int {
        ((quarterTurns + (rotateLandscape && landscape ? 1 : 0)) % 4 + 4) % 4
    }

    /// Sets up `context` so that drawing an upright picture at the origin fills `box` after it has
    /// been turned clockwise. For odd turns, draw it at (box.height, box.width).
    private static func turnClockwise(_ context: CGContext, box: CGSize, turns: Int) {
        switch turns {
        case 1: context.translateBy(x: 0, y: box.height)
        case 2: context.translateBy(x: box.width, y: box.height)
        case 3: context.translateBy(x: box.width, y: 0)
        default: return
        }
        context.rotate(by: -.pi / 2 * CGFloat(turns))
    }

    /// The longest side to decode at: just over what a 384-wide print needs, never more than the original.
    static func decodeSize(width sourceWidth: Int, height sourceHeight: Int) -> Int {
        let scale = min(1, Double(width) / Double(sourceWidth))
        let needed = Int((Double(max(sourceWidth, sourceHeight)) * scale).rounded(.up))
        return min(max(sourceWidth, sourceHeight), needed + 1)
    }

    /// Renders the first page of a PDF at the full print width (PDFs are vector, so they scale up cleanly).
    private static func preparePDF(_ data: Data, rotateLandscape: Bool, quarterTurns: Int) throws(ImageError) -> PreparedImage {
        guard let provider = CGDataProvider(data: data as CFData),
              let document = CGPDFDocument(provider),
              document.numberOfPages > 0,
              let page = document.page(at: 1)
        else { throw .unreadable }

        let box = page.getBoxRect(.cropBox)
        let quarterTurned = page.rotationAngle % 180 != 0
        let pageWidth = quarterTurned ? box.height : box.width
        let pageHeight = quarterTurned ? box.width : box.height
        guard pageWidth > 0, pageHeight > 0 else { throw .unreadable }

        let turns = totalTurns(landscape: pageWidth > pageHeight, rotateLandscape: rotateLandscape, quarterTurns)
        let (printWidth, printHeight) = turns % 2 == 1 ? (pageHeight, pageWidth) : (pageWidth, pageHeight)
        let scale = Double(width) / printWidth
        let fullHeight = max(1, Int((printHeight * scale).rounded()))
        let rows = min(fullHeight, maximumRows)
        let grey = renderCanvas(rows: rows) { context in
            // Align the top of the page with the top of the canvas, then scale up to 384 wide.
            context.translateBy(x: 0, y: CGFloat(rows - fullHeight))
            turnClockwise(context, box: CGSize(width: width, height: fullHeight), turns: turns)
            context.scaleBy(x: scale, y: scale)
            // Handles the page's own rotation and crop-box offset at its natural size.
            context.concatenate(page.getDrawingTransform(
                .cropBox, rect: CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight),
                rotate: 0, preserveAspectRatio: true))
            context.drawPDFPage(page)
        }
        return PreparedImage(grey: grey, wasShortened: fullHeight > maximumRows, pageCount: document.numberOfPages)
    }

    /// Draws onto a white 384-wide canvas and converts the result to greyscale.
    private static func renderCanvas(rows: Int, draw: (CGContext) -> Void) -> GreyImage {
        var rgba = [UInt8](repeating: 255, count: width * rows * 4)
        rgba.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: width, height: rows, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: rows))
            draw(context)
        }

        var grey = [UInt8](repeating: 255, count: width * rows)
        for index in grey.indices {
            let r = Int(rgba[index * 4]), g = Int(rgba[index * 4 + 1]), b = Int(rgba[index * 4 + 2])
            // Rec. 601 luma. The canvas starts white, so transparent areas are already white.
            grey[index] = UInt8((299 * r + 587 * g + 114 * b + 500) / 1000)
        }
        return GreyImage(width: width, height: rows, pixels: grey)
    }
}
