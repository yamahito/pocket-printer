/// The same gradient and picture prepared three ways, to see on paper which looks best,
/// with a repeated patch of one shade to see how much the print head warming up matters.
public enum ComparisonStrip {
    struct Section {
        let name: String
        let title: String
        let label: Range<Int>
        let gradient: Range<Int>
        let picture: Range<Int>
    }

    static let patchColumns = 304..<376
    private static let labelRows = 36, gradientRows = 48, pictureRows = 128, gap = 8
    private static let sectionRows = labelRows + gradientRows + gap + pictureRows + gap

    static let sections: [Section] = [("A", "A  1-bit"), ("B", "B  shades"), ("C", "C  0, 12, 15")].enumerated().map { index, names in
        let top = index * sectionRows
        let gradient = top + labelRows
        let picture = gradient + gradientRows + gap
        return Section(
            name: names.0, title: names.1, label: top..<gradient,
            gradient: gradient..<(gradient + gradientRows), picture: picture..<(picture + pictureRows))
    }

    /// Beside each label, and once more at the end.
    static let patches: [Range<Int>] = (0...3).map { ($0 * sectionRows + 4)..<($0 * sectionRows + labelRows - 4) }

    static let gradient = GreyImage(
        width: ShadeImage.width, height: gradientRows,
        pixels: (0..<ShadeImage.width * gradientRows).map {
            UInt8(255 - ($0 % ShadeImage.width) * 255 / (ShadeImage.width - 1))
        })

    /// A lit ball and its shadow, with a light sky, a mid-grey floor and a dark block.
    static let picture: GreyImage = {
        let width = ShadeImage.width
        var image = GreyImage(width: width, height: pictureRows, pixels: Array(repeating: 255, count: width * pictureRows))
        for y in 0..<pictureRows {
            for x in 0..<width {
                var grey = y < 80 ? 250 - Double(y) * 0.5 : 170 - Double(y - 80)
                // Shadow.
                let sx = (Double(x) - 165) / 75, sy = (Double(y) - 108) / 12
                let shadow = max(0, 1 - (sx * sx + sy * sy).squareRoot())
                grey *= 1 - 0.8 * shadow
                // Ball, lit from the top left.
                let bx = (Double(x) - 130) / 54, by = (Double(y) - 58) / 54
                let r2 = bx * bx + by * by
                if r2 <= 1 {
                    let light = -0.5 * bx - 0.6 * by + 0.62 * (1 - r2).squareRoot()
                    grey = 18 + 237 * min(1, max(0, light))
                }
                // Dark block, with a lighter side.
                if (260..<340).contains(x), (30..<110).contains(y) { grey = x < 310 ? 20 : 130 }
                image[x, y] = UInt8(min(255, max(0, grey)))
            }
        }
        return image
    }()

    public static func make() -> ShadeImage {
        let width = ShadeImage.width
        var image = ShadeImage(height: sections.count * sectionRows + labelRows)
        func place(_ shades: [UInt8], _ rows: Range<Int>) {
            for y in rows { for x in 0..<width { image[x, y] = shades[(y - rows.lowerBound) * width + x] } }
        }
        func photoStyle(_ grey: GreyImage) -> [UInt8] {
            Dither.apply(DitherMode.floydSteinberg, to: grey).map { $0 ? 15 : 0 }
        }
        let styles: [(GreyImage) -> [UInt8]] = [
            photoStyle,
            { Dither.apply(ShadePalette.measured, to: $0) },
            { Dither.apply(ShadePalette.threeShades, to: $0) },
        ]
        for (section, style) in zip(sections, styles) {
            let label = StripText.draw([(section.title, 24, 100)], height: labelRows)
            place(label.pixels.map { $0 < 128 ? 15 : 0 }, section.label)
            place(style(gradient), section.gradient)
            place(style(picture), section.picture)
        }
        for patch in patches { for y in patch { for x in patchColumns { image[x, y] = 13 } } }
        return image
    }
}
