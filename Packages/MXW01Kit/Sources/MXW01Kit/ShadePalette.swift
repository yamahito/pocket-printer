/// The shades an image may use, from white to black, and how light each one looks on paper
/// (255 is bare paper, 0 is as dark as it gets).
public struct ShadePalette: Equatable, Sendable {
    public struct Entry: Equatable, Sendable {
        public let shade: UInt8
        public let grey: UInt8
    }

    public let entries: [Entry]

    private init(_ entries: [(shade: UInt8, grey: UInt8)]) {
        self.entries = entries.map { Entry(shade: $0.shade, grey: $0.grey) }
    }

    /// All 16 shades, as if evenly spaced.
    public static let even = ShadePalette((0...15).map { ($0, 255 - $0 * 17) })

    /// Only shades that show, with their lightness as measured from one photo of the greyscale
    /// strip at darkness 100, in the middle of each bar. A guide, not a calibration.
    public static let measured = ShadePalette([
        (0, 255), (7, 216), (8, 214), (9, 206), (10, 203), (11, 180), (12, 128), (13, 52), (14, 26), (15, 0),
    ])

    /// White, one mid-grey and black.
    public static let threeShades = ShadePalette([(0, 255), (12, 128), (15, 0)])

    func nearest(to grey: Float) -> Entry {
        entries.min { abs(Float($0.grey) - grey) < abs(Float($1.grey) - grey) }!
    }
}

extension Dither {
    /// Turns a greyscale image into shades, spreading each pixel's rounding error to its
    /// neighbours (Floyd–Steinberg).
    public static func apply(_ palette: ShadePalette, to grey: GreyImage) -> [UInt8] {
        let width = grey.width
        var levels = grey.pixels.map(Float.init)
        var shades = [UInt8](repeating: 0, count: levels.count)
        for y in 0..<grey.height {
            for x in 0..<width {
                let index = y * width + x
                let chosen = palette.nearest(to: levels[index])
                shades[index] = chosen.shade
                let error = levels[index] - Float(chosen.grey)
                if x + 1 < width { levels[index + 1] += error * 7 / 16 }
                if y + 1 < grey.height {
                    let below = index + width
                    if x > 0 { levels[below - 1] += error * 3 / 16 }
                    levels[below] += error * 5 / 16
                    if x + 1 < width { levels[below + 1] += error * 1 / 16 }
                }
            }
        }
        return shades
    }
}
