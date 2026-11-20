import Foundation
import Observation

/// Holds what will be printed: the test pattern or a chosen image, the dithering mode, and the
/// preview. What you see in the preview is exactly what gets sent to the printer.
@MainActor
@Observable
public final class PrintComposer {
    public enum Source: Equatable, Sendable {
        case testPattern
        case image(PreparedImage)
    }

    public private(set) var source: Source = .testPattern
    public var mode: DitherMode { didSet { updatePreview() } }
    public private(set) var preview: MonochromeImage
    /// Something worth knowing about the chosen image, such as it being cut short.
    public private(set) var notice: String?
    /// Why the last chosen file couldn't be used.
    public private(set) var errorMessage: String?
    public private(set) var isLoading = false

    public init(mode: DitherMode = .floydSteinberg) {
        self.mode = mode
        preview = TestPattern.make()
    }

    public var raster: PrintRaster { PrintRaster(preview) }

    public func load(_ data: Data) async {
        isLoading = true
        defer { isLoading = false }
        do {
            // Decoding and scaling happen off the main thread.
            let prepared = try await Task.detached(priority: .userInitiated) {
                try ImagePreparation.prepare(data)
            }.value
            source = .image(prepared)
            notice = Self.notice(for: prepared)
            errorMessage = nil
            updatePreview()
        } catch let error as ImageError {
            errorMessage = error.message
        } catch {
            errorMessage = ImageError.unreadable.message
        }
    }

    private static func notice(for prepared: PreparedImage) -> String? {
        if prepared.pageCount > 1 { return "Page 1 of \(prepared.pageCount) will print." }
        if prepared.wasShortened { return "This image is longer than 1 metre, so only the top metre will print." }
        return nil
    }

    public func useTestPattern() {
        source = .testPattern
        notice = nil
        errorMessage = nil
        updatePreview()
    }

    private func updatePreview() {
        switch source {
        case .testPattern: preview = TestPattern.make()
        case .image(let prepared): preview = MonochromeImage(prepared.grey, mode: mode)
        }
    }
}
