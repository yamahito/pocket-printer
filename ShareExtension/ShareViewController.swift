import MXW01Bluetooth
import MXW01Kit
import Observation
import PocketPrinterUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The share sheet entry point. Loads the one shared image or PDF into memory (nothing is saved),
/// shows the print sheet, and lets go of the printer as soon as the sheet closes.
final class ShareViewController: UIViewController {
    private lazy var flow: ShareSheetFlow = {
        let settings = SharedSettings.appGroupSettings()
        let printer = PrinterController(transport: BluetoothPrinterTransport(), book: settings.printers)
        return ShareSheetFlow(printer: printer, settings: settings)
    }()
    private var isClosing = false

    override func viewDidLoad() {
        super.viewDidLoad()
        let host = UIHostingController(rootView: ShareSheetView(flow: flow) { [weak self] in self?.close() })
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)

        keepSheetOpenWhileSending()
        loadSharedFile()
        Task { await flow.sheetOpened() }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        // Swiped away, cancelled or done: release the printer straight away.
        Task { await flow.sheetClosed() }
    }

    private func close() {
        guard !isClosing else { return }
        isClosing = true
        Task {
            await flow.sheetClosed()
            extensionContext?.completeRequest(returningItems: nil)
        }
    }

    /// Stops the sheet being swiped away while image data is going to the printer.
    private func keepSheetOpenWhileSending() {
        withObservationTracking {
            isModalInPresentation = !flow.canDismiss
        } onChange: { [weak self] in
            Task { @MainActor in self?.keepSheetOpenWhileSending() }
        }
    }

    private func loadSharedFile() {
        let attachments = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        // A PDF first, so it isn't mistaken for a picture of itself.
        let type = [UTType.pdf, .image].first { type in
            attachments.contains { $0.hasItemConformingToTypeIdentifier(type.identifier) }
        }
        guard let type, let attachment = attachments.first(where: { $0.hasItemConformingToTypeIdentifier(type.identifier) })
        else {
            Task { await flow.load(Data()) }  // shows "can't read" rather than an empty sheet
            return
        }
        attachment.loadDataRepresentation(forTypeIdentifier: type.identifier) { [flow] data, _ in
            Task { @MainActor in await flow.load(data ?? Data()) }
        }
    }
}
