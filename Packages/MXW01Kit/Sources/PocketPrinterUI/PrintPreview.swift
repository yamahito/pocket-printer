import CoreGraphics
import Foundation
import MXW01Kit
import SwiftUI

/// Shows an image the way it will come out of the printer.
public struct PrintPreview: View {
    let image: PrintImage

    public init(image: PrintImage) {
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

extension PrintImage {
    var cgImage: CGImage? {
        let grey = grey
        guard let provider = CGDataProvider(data: Data(grey.pixels) as CFData) else { return nil }
        return CGImage(
            width: grey.width, height: grey.height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: grey.width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
