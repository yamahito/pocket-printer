import MXW01Bluetooth
import MXW01Kit
import SwiftUI

@main
struct PocketPrinterApp: App {
    @State private var printer = makeController()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView(printer: printer)
        }
        .onChange(of: scenePhase) { _, phase in
            // Free the printer for other devices as soon as we're not in front.
            if phase == .background {
                Task { await printer.enteredBackground() }
            } else if phase == .active {
                // The share sheet may have switched printer.
                printer.book.reload()
                Task { await printer.checkBattery() }
            }
        }
    }

    private static func makeController() -> PrinterController {
        #if DEBUG && targetEnvironment(simulator)
        if let demo = DemoPrinters.controller() { return demo }
        #endif
        return PrinterController(
            transport: BluetoothPrinterTransport(), book: SharedSettings.appGroupSettings().printers)
    }
}
