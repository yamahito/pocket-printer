/// A 1-bit image exactly as wide as the print head. `true` means black.
public struct MonochromeImage: Equatable, Sendable {
    public static let width = 384
    public let height: Int
    private var pixels: [Bool]

    public init(height: Int) {
        self.height = height
        pixels = Array(repeating: false, count: Self.width * height)
    }

    init(height: Int, pixels: [Bool]) {
        precondition(pixels.count == Self.width * height)
        self.height = height
        self.pixels = pixels
    }

    public subscript(x: Int, y: Int) -> Bool {
        get { pixels[y * Self.width + x] }
        set { pixels[y * Self.width + x] = newValue }
    }

    /// One image after another, top to bottom, with `gap` blank rows between them.
    static func stacked(_ images: [MonochromeImage], gap: Int) -> MonochromeImage {
        let blank = Array(repeating: false, count: width * gap)
        var pixels: [Bool] = []
        for (index, image) in images.enumerated() {
            if index > 0 { pixels += blank }
            pixels += image.pixels
        }
        return MonochromeImage(height: pixels.count / width, pixels: pixels)
    }

    public func rotated180() -> MonochromeImage {
        var copy = self
        copy.pixels.reverse()
        return copy
    }
}

/// Image rows packed for the data characteristic (AE03):
/// 48 bytes per row, leftmost pixel in bit 0, black = 1, padded with white to at least 90 rows.
public struct PrintRaster: Equatable, Sendable {
    public static let bytesPerRow = MonochromeImage.width / 8
    public static let minimumBytes = 90 * bytesPerRow

    public let bytes: [UInt8]
    public var lineCount: Int { bytes.count / Self.bytesPerRow }

    public init(_ image: MonochromeImage) {
        var bytes = [UInt8]()
        bytes.reserveCapacity(max(Self.minimumBytes, image.height * Self.bytesPerRow))
        for y in 0..<image.height {
            for byteIndex in 0..<Self.bytesPerRow {
                var value: UInt8 = 0
                for bit in 0..<8 where image[byteIndex * 8 + bit, y] {
                    value |= 1 << bit
                }
                bytes.append(value)
            }
        }
        if bytes.count < Self.minimumBytes {
            bytes += Array(repeating: 0, count: Self.minimumBytes - bytes.count)
        }
        self.bytes = bytes
    }
}

/// A pattern for checking the printer: a block at top left, stripes, a checkerboard
/// and an arrow pointing up, so it is obvious on paper if the output is upside down or mirrored.
public enum TestPattern {
    public static func make() -> MonochromeImage {
        let w = MonochromeImage.width
        var image = MonochromeImage(height: 140)
        func fill(_ xs: Range<Int>, _ ys: Range<Int>) {
            for y in ys { for x in xs { image[x, y] = true } }
        }
        // Orientation marker: solid block at the top left only.
        fill(0..<64, 0..<32)
        // Vertical stripes of width 1, 2, 4 and 8 pixels.
        for (index, stripe) in [1, 2, 4, 8].enumerated() {
            let start = index * 96
            for x in stride(from: start, to: start + 96, by: stripe * 2) {
                fill(x..<min(x + stripe, start + 96), 40..<64)
            }
        }
        // Checkerboard of 8-pixel squares.
        for y in 72..<104 { for x in 0..<w where (x / 8 + y / 8) % 2 == 0 { image[x, y] = true } }
        // Arrow pointing up (towards the top of the image).
        for y in 108..<140 {
            let half = y - 108
            fill((w / 2 - half)..<(w / 2 + half + 1), y..<(y + 1))
        }
        return image
    }
}
