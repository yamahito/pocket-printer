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
    /// Spreads only three quarters of the error, so light areas stay clean and dark ones solid.
    case atkinson
    /// Compares each pixel with a repeating 8 by 8 pattern, for a regular texture.
    case bayer
    /// Plain black-or-white at 50% grey. Best for text and line art.
    case threshold

    public var label: String {
        switch self {
        case .floydSteinberg: "\(shortLabel) (Floyd–Steinberg)"
        case .atkinson: "\(shortLabel) (Atkinson)"
        case .bayer: "\(shortLabel) (Bayer)"
        case .threshold: "\(shortLabel) (threshold)"
        }
    }

    var shortLabel: String {
        switch self {
        case .floydSteinberg: "Photo"
        case .atkinson: "Crisp"
        case .bayer: "Pattern"
        case .threshold: "Text"
        }
    }
}

public enum Dither {
    /// Turns a greyscale image into black (`true`) and white pixels, row by row.
    public static func apply(_ mode: DitherMode, to grey: GreyImage) -> [Bool] {
        switch mode {
        case .threshold: grey.pixels.map { $0 < 128 }
        case .floydSteinberg: floydSteinberg(grey)
        case .atkinson: atkinson(grey)
        case .bayer: bayer(grey)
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

    private static func atkinson(_ grey: GreyImage) -> [Bool] {
        let width = grey.width
        var levels = grey.pixels.map(Float.init)
        var black = [Bool](repeating: false, count: levels.count)
        for y in 0..<grey.height {
            for x in 0..<width {
                let index = y * width + x
                let old = levels[index]
                let isBlack = old < 128
                black[index] = isBlack
                let share = (old - (isBlack ? 0 : 255)) / 8
                if x + 1 < width { levels[index + 1] += share }
                if x + 2 < width { levels[index + 2] += share }
                if y + 1 < grey.height {
                    let below = index + width
                    if x > 0 { levels[below - 1] += share }
                    levels[below] += share
                    if x + 1 < width { levels[below + 1] += share }
                }
                if y + 2 < grey.height { levels[index + width * 2] += share }
            }
        }
        return black
    }

    private static let bayerMatrix = [
        0, 32, 8, 40, 2, 34, 10, 42,
        48, 16, 56, 24, 50, 18, 58, 26,
        12, 44, 4, 36, 14, 46, 6, 38,
        60, 28, 52, 20, 62, 30, 54, 22,
        3, 35, 11, 43, 1, 33, 9, 41,
        51, 19, 59, 27, 49, 17, 57, 25,
        15, 47, 7, 39, 13, 45, 5, 37,
        63, 31, 55, 23, 61, 29, 53, 21,
    ]

    private static func bayer(_ grey: GreyImage) -> [Bool] {
        // The cut-offs run from 2 to 254, so pure black and pure white stay solid.
        let cutOffs = bayerMatrix.map { $0 * 4 + 2 }
        return grey.pixels.indices.map { index in
            Int(grey.pixels[index]) < cutOffs[(index / grey.width % 8) * 8 + index % grey.width % 8]
        }
    }
}

extension MonochromeImage {
    /// Dithers a greyscale image that is exactly as wide as the print head.
    public init(_ grey: GreyImage, mode: DitherMode) {
        precondition(grey.width == Self.width, "prepare the image to 384 pixels wide first")
        self.init(height: grey.height, pixels: Dither.apply(mode, to: grey))
    }
}
