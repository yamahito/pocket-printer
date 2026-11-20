import CoreGraphics
import Foundation
import MXW01Kit
import SwiftUI

/// Shows a 1-bit image the way it will come out of the printer.
public struct MonochromePreview: View {
    let image: MonochromeImage

    public init(image: MonochromeImage) {
        self.image = image
    }

    public var body: some View {
        if let cgImage = image.cgImage {
            Image(decorative: cgImage, scale: 1)
                .interpolation(.none)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .background(.white)
                .accessibilityElement()
                .accessibilityLabel("Print preview")
                .accessibilityIdentifier("printPreview")
        }
    }
}

extension MonochromeImage {
    var cgImage: CGImage? {
        var grey = [UInt8](repeating: 255, count: Self.width * height)
        for y in 0..<height {
            for x in 0..<Self.width where self[x, y] { grey[y * Self.width + x] = 0 }
        }
        guard let provider = CGDataProvider(data: Data(grey) as CFData) else { return nil }
        return CGImage(
            width: Self.width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: Self.width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
