/// An image in 16 shades, exactly as wide as the print head. 0 is white and 15 is black.
public struct ShadeImage: Equatable, Sendable {
    public static let width = MonochromeImage.width
    public let height: Int
    private var shades: [UInt8]

    public init(height: Int) {
        self.height = height
        shades = Array(repeating: 0, count: Self.width * height)
    }

    public subscript(x: Int, y: Int) -> UInt8 {
        get { shades[y * Self.width + x] }
        set {
            precondition(newValue <= 15, "there are only 16 shades")
            shades[y * Self.width + x] = newValue
        }
    }

    public static func nearestShade(to grey: UInt8) -> UInt8 { UInt8((255 - Int(grey) + 8) / 17) }
}

/// What will be printed, in black and white or in shades.
public enum PrintImage: Equatable, Sendable {
    case monochrome(MonochromeImage)
    case greyscale(ShadeImage)

    public var height: Int {
        switch self {
        case .monochrome(let image): image.height
        case .greyscale(let image): image.height
        }
    }

    /// The image as it looks on paper: 0 is black, 255 is white.
    public var grey: GreyImage {
        let width = MonochromeImage.width
        var grey = GreyImage(width: width, height: height, pixels: Array(repeating: 255, count: width * height))
        for y in 0..<height {
            for x in 0..<width {
                grey[x, y] = switch self {
                case .monochrome(let image): image[x, y] ? 0 : 255
                case .greyscale(let image): 255 - image[x, y] * 17
                }
            }
        }
        return grey
    }
}

extension PrintRaster {
    public init(_ image: PrintImage) {
        switch image {
        case .monochrome(let image): self.init(image)
        case .greyscale(let image): self.init(image)
        }
    }
}
