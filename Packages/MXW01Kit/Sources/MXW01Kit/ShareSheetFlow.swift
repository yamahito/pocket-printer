import Foundation
import Observation

/// The share sheet's behaviour: print the shared image with the saved settings, close by itself
/// once the printer confirms, refuse to close mid-send, and release the printer as soon as it closes.
@MainActor
@Observable
public final class ShareSheetFlow {
    public let printer: PrinterController
    public let composer: PrintComposer
    /// Set once a print has finished and the short pause has passed; the sheet should then close.
    public private(set) var shouldClose = false

    public var printers: PrinterBook { settings.printers }

    private let settings: SharedSettings
    private let closeDelay: Duration

    public init(printer: PrinterController, settings: SharedSettings, closeDelay: Duration = .seconds(1)) {
        self.printer = printer
        self.settings = settings
        self.closeDelay = closeDelay
        composer = PrintComposer(mode: settings.ditherMode, tone: settings.tone, rotatesLandscape: settings.rotateLandscape)
        intensity = settings.intensity
    }

    /// Darkness for this and later prints, in the app too.
    public var intensity: UInt8 {
        didSet { settings.intensity = intensity }
    }

    public var mode: DitherMode {
        get { composer.mode }
        set {
            composer.mode = newValue
            settings.ditherMode = newValue
        }
    }

    /// Brightness and contrast for this and later prints, in the app too.
    public var tone: Tone {
        get { composer.tone }
        set {
            composer.tone = newValue
            settings.tone = newValue
        }
    }

    public func setRotatesLandscape(_ rotates: Bool) async {
        settings.rotateLandscape = rotates
        await composer.setRotatesLandscape(rotates)
    }

    /// False while image data is being sent, so a half-sent job can't be abandoned.
    public var canDismiss: Bool { printer.job != .printing }

    public func load(_ data: Data) async {
        await composer.load(data)
    }

    public func print() async {
        await printer.print(composer.raster, intensity: intensity)
        guard case .finished = printer.job else { return }
        try? await Task.sleep(for: closeDelay)
        shouldClose = true
    }

    /// Call when the sheet appears: quietly reads the active printer's battery.
    public func sheetOpened() async {
        await printer.checkBattery()
    }

    /// Call when the sheet goes away for any reason.
    public func sheetClosed() async {
        printer.cancelConnecting()
        await printer.disconnect()
    }
}
