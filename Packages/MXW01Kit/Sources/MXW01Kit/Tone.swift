import Foundation

/// Brightness and contrast, applied before a picture is turned into dots.
/// Pure black and pure white never change, so blank paper stays blank.
public struct Tone: Equatable, Sendable {
    /// -100 (darkest) to 100 (lightest). 0 changes nothing.
    public let brightness: Int
    /// -100 (flattest) to 100 (strongest). 0 changes nothing.
    public let contrast: Int

    public static let range = -100...100

    public init(brightness: Int = 0, contrast: Int = 0) {
        self.brightness = Self.clamped(brightness)
        self.contrast = Self.clamped(contrast)
    }

    private static func clamped(_ value: Int) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }

    public func apply(to image: GreyImage) -> GreyImage {
        guard self != Tone() else { return image }
        let table = (0...255).map { adjusted(Double($0) / 255) }
        return GreyImage(width: image.width, height: image.height, pixels: image.pixels.map { table[Int($0)] })
    }

    /// Contrast bends the tones either side of mid-grey apart or together; brightness then shifts
    /// the mid-tones.
    private func adjusted(_ level: Double) -> UInt8 {
        let steepness = pow(2, Double(contrast) / 50)
        let contrasted = level < 0.5 ? pow(2 * level, steepness) / 2 : 1 - pow(2 * (1 - level), steepness) / 2
        let lightened = pow(contrasted, pow(2, -Double(brightness) / 50))
        return UInt8((lightened * 255).rounded())
    }
}
