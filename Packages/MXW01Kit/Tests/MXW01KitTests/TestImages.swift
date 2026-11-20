import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Builds small image files in memory for tests.
enum TestImages {
    struct RGBA { var r, g, b, a: UInt8 }
    static let black = RGBA(r: 0, g: 0, b: 0, a: 255)
    static let white = RGBA(r: 255, g: 255, b: 255, a: 255)
    static let clear = RGBA(r: 0, g: 0, b: 0, a: 0)

    /// An image file whose pixel at (x, y), counting from the top left, is `colour(x, y)`.
    static func make(width: Int, height: Int, type: UTType = .png, orientation: Int? = nil,
                     colour: (Int, Int) -> RGBA) -> Data {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let c = colour(x, y)
                let i = (y * width + x) * 4
                // Premultiplied alpha, as CoreGraphics expects.
                bytes[i] = UInt8(Int(c.r) * Int(c.a) / 255)
                bytes[i + 1] = UInt8(Int(c.g) * Int(c.a) / 255)
                bytes[i + 2] = UInt8(Int(c.b) * Int(c.a) / 255)
                bytes[i + 3] = c.a
            }
        }
        let context = CGContext(
            data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let image = context.makeImage()!

        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)!
        var properties: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 1.0]
        if let orientation { properties[kCGImagePropertyOrientation] = orientation }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        CGImageDestinationFinalize(destination)
        return data as Data
    }

    /// A PDF whose pages are `width` × `height` points. On page 1 the top `blackTop` points are black;
    /// later pages are blank.
    static func pdf(width: Double, height: Double, pages: Int, blackTop: Double) -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: width, height: height)
        let consumer = CGDataConsumer(data: data)!
        let context = CGContext(consumer: consumer, mediaBox: &box, nil)!
        for page in 1...pages {
            context.beginPDFPage(nil)
            if page == 1 {
                context.setFillColor(CGColor(gray: 0, alpha: 1))
                // PDF space counts y from the bottom.
                context.fill(CGRect(x: 0, y: height - blackTop, width: width, height: blackTop))
            }
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }
}
