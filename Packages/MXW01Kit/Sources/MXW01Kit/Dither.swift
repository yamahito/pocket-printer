/// An 8-bit greyscale image: 0 is black, 255 is white.
public struct GreyImage: Equatable, Sendable {
    public let width: Int
    public let height: Int
    public var pixels: [UInt8]

    public init(width: Int, height: Int, pixels: [UInt8]) {
        precondition(pixels.count == width * height, "pixel count must match the size")
        self.width = width
        self.height = height
        self.pixels = pixels
    }

    public subscript(x: Int, y: Int) -> UInt8 {
        get { pixels[y * width + x] }
        set { pixels[y * width + x] = newValue }
    }
}

public enum DitherMode: String, CaseIterable, Sendable {
    /// Spreads each pixel's rounding error to its neighbours. Best for photos.
    case floydSteinberg
    /// Plain black-or-white at 50% grey. Best for text and line art.
    case threshold

    public var label: String {
        switch self {
        case .floydSteinberg: "Photo (Floyd–Steinberg)"
        case .threshold: "Text (threshold)"
        }
    }
}

public enum Dither {
    /// Turns a greyscale image into black (`true`) and white pixels, row by row.
    public static func apply(_ mode: DitherMode, to grey: GreyImage) -> [Bool] {
        switch mode {
        case .threshold: grey.pixels.map { $0 < 128 }
        case .floydSteinberg: floydSteinberg(grey)
        }
    }

    private static func floydSteinberg(_ grey: GreyImage) -> [Bool] {
        let width = grey.width
        var levels = grey.pixels.map(Float.init)
        var black = [Bool](repeating: false, count: levels.count)
        for y in 0..<grey.height {
            for x in 0..<width {
                let index = y * width + x
                let old = levels[index]
                let isBlack = old < 128
                black[index] = isBlack
                let error = old - (isBlack ? 0 : 255)
                if x + 1 < width { levels[index + 1] += error * 7 / 16 }
                if y + 1 < grey.height {
                    let below = index + width
                    if x > 0 { levels[below - 1] += error * 3 / 16 }
                    levels[below] += error * 5 / 16
                    if x + 1 < width { levels[below + 1] += error * 1 / 16 }
                }
            }
        }
        return black
    }
}

extension MonochromeImage {
    /// Dithers a greyscale image that is exactly as wide as the print head.
    public init(_ grey: GreyImage, mode: DitherMode) {
        precondition(grey.width == Self.width, "prepare the image to 384 pixels wide first")
        self.init(height: grey.height, pixels: Dither.apply(mode, to: grey))
    }
}
