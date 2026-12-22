import Foundation
import Observation

/// Holds what will be printed: the test pattern, the comparison picture or a chosen image, the dithering mode, and the
/// preview. What you see in the preview is exactly what gets sent to the printer.
@MainActor
@Observable
public final class PrintComposer {
    public enum Source: Equatable, Sendable {
        case testPattern
        case comparison
        case image(PreparedImage)
    }

    public private(set) var source: Source = .testPattern
    public var mode: DitherMode { didSet { updatePreview() } }
    /// Brightness and contrast, for pictures but not the test pattern.
    public var tone: Tone { didSet { if tone != oldValue { updatePreview() } } }
    public private(set) var preview: MonochromeImage
    /// Something worth knowing about the chosen image, such as it being cut short.
    public private(set) var notice: String?
    /// Why the last chosen file couldn't be used.
    public private(set) var errorMessage: String?
    public private(set) var isLoading = false
    /// Turn landscape pictures so their long side runs along the paper.
    public private(set) var rotatesLandscape: Bool
    /// A file, kept in memory only, and how many quarter turns by hand it has been given.
    private struct Choice: Sendable {
        var data: Data
        var quarterTurns = 0
    }
    /// What the preview shows.
    private var chosen: Choice?
    /// What is being prepared now, if anything.
    private var preparing: Choice?
    /// Counts requests, so that only the newest one changes the preview.
    private var request = 0

    public init(mode: DitherMode = .floydSteinberg, tone: Tone = Tone(), rotatesLandscape: Bool = false) {
        self.mode = mode
        self.tone = tone
        self.rotatesLandscape = rotatesLandscape
        preview = TestPattern.make()
    }

    /// Changes the setting and starts afresh, forgetting any turns by hand.
    public func setRotatesLandscape(_ rotates: Bool) async {
        rotatesLandscape = rotates
        if var choice = preparing ?? chosen {
            choice.quarterTurns = 0
            await prepare(choice)
        }
    }

    /// Turns the picture a quarter turn clockwise, for this picture only.
    public func turn() async {
        guard var choice = preparing ?? chosen else { return }
        choice.quarterTurns = (choice.quarterTurns + 1) % 4
        await prepare(choice)
    }

    /// A picture of the user's own, which can be turned.
    public var hasChosenPicture: Bool {
        if case .image = source { true } else { false }
    }

    public var raster: PrintRaster { PrintRaster(preview) }

    public func load(_ data: Data) async {
        await prepare(Choice(data: data))
    }

    private func prepare(_ choice: Choice) async {
        request += 1
        let thisRequest = request
        preparing = choice
        isLoading = true
        let rotate = rotatesLandscape
        // Decoding and scaling happen off the main thread.
        let result = await Task.detached(priority: .userInitiated) {
            Result { try ImagePreparation.prepare(
                choice.data, rotateLandscape: rotate, quarterTurns: choice.quarterTurns) }
        }.value

        guard thisRequest == request else { return }  // a newer request has taken over
        preparing = nil
        isLoading = false
        switch result {
        case .success(let prepared):
            source = .image(prepared)
            chosen = choice
            notice = Self.notice(for: prepared)
            errorMessage = nil
            updatePreview()
        case .failure(let error):
            errorMessage = (error as? ImageError ?? .unreadable).message
        }
    }

    private static func notice(for prepared: PreparedImage) -> String? {
        if prepared.pageCount > 1 { return "Page 1 of \(prepared.pageCount) will print." }
        if prepared.wasShortened { return "This image is longer than 1 metre, so only the top metre will print." }
        return nil
    }

    public func useTestPattern() { useBuiltIn(.testPattern) }

    /// The gradient and picture for comparing styles on paper.
    public func useComparisonPicture() { useBuiltIn(.comparison) }

    private func useBuiltIn(_ builtIn: Source) {
        request += 1  // drop anything still being prepared
        preparing = nil
        isLoading = false
        source = builtIn
        chosen = nil
        notice = nil
        errorMessage = nil
        updatePreview()
    }

    private func updatePreview() {
        switch source {
        case .testPattern: preview = TestPattern.make()
        case .comparison: preview = ComparisonPicture.make(mode: mode, tone: tone)
        case .image(let prepared): preview = MonochromeImage(tone.apply(to: prepared.grey), mode: mode)
        }
    }
}
