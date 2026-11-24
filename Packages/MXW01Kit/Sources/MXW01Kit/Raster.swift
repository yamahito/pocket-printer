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

    public func rotated180() -> MonochromeImage {
        var copy = self
        copy.pixels.reverse()
        return copy
    }
}

/// Image rows packed for the data characteristic (AE03), padded with white to at least 90 rows.
public struct PrintRaster: Equatable, Sendable {
    public static let minimumRows = 90

    public let mode: PrintMode
    public let bytes: [UInt8]
    public var lineCount: Int { bytes.count / mode.bytesPerRow }

    /// 48 bytes per row, leftmost pixel in bit 0, black = 1.
    public init(_ image: MonochromeImage) {
        self.init(mode: .monochrome, height: image.height) { byteIndex, y in
            var value: UInt8 = 0
            for bit in 0..<8 where image[byteIndex * 8 + bit, y] {
                value |= 1 << bit
            }
            return value
        }
    }

    /// 192 bytes per row, left pixel of each pair in the high half, black = 15.
    public init(_ image: ShadeImage) {
        self.init(mode: .greyscale, height: image.height) { byteIndex, y in
            image[byteIndex * 2, y] << 4 | image[byteIndex * 2 + 1, y]
        }
    }

    private init(mode: PrintMode, height: Int, byteAt: (_ index: Int, _ y: Int) -> UInt8) {
        var bytes = [UInt8]()
        let rows = max(Self.minimumRows, height)
        bytes.reserveCapacity(rows * mode.bytesPerRow)
        for y in 0..<height {
            for index in 0..<mode.bytesPerRow { bytes.append(byteAt(index, y)) }
        }
        bytes += Array(repeating: 0, count: rows * mode.bytesPerRow - bytes.count)
        self.mode = mode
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
