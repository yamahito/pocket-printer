#if DEBUG && targetEnvironment(simulator)
import Foundation
import MXW01Kit

/// Pretend printers for UI tests: the simulator has no Bluetooth.
/// Launch with `-demoPrinters` to start with none saved, `-demoTwoSaved` to start with two,
/// or `-demoReset` to clear them and the style, brightness and contrast.
enum DemoPrinters {
    @MainActor
    static func controller() -> PrinterController? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let defaults = UserDefaults(suiteName: SharedSettings.appGroup),
              !Set(arguments).isDisjoint(with: ["-demoPrinters", "-demoTwoSaved", "-demoReset"]) else { return nil }
        let book = PrinterBook(defaults: defaults)
        for saved in book.printers { book.remove(saved.id) }
        if arguments.contains("-demoTwoSaved") {
            book.add(DemoTransport.far, name: "Study")
            book.add(DemoTransport.near, name: "Kitchen")
        }
        if arguments.contains("-demoReset") {
            let settings = SharedSettings(defaults: defaults)
            settings.ditherMode = .floydSteinberg
            settings.tone = Tone()
        }
        return PrinterController(
            transport: DemoTransport(), book: book, findDuration: .seconds(1))
    }
}

/// Finds two printers, neither of which answers.
private final class DemoTransport: PrinterTransport {
    static let near = PrinterID("3B0C7D52-1111-4B5C-9F00-0000000A11CE")
    static let far = PrinterID("3B0C7D52-2222-4B5C-9F00-00000000B0BB")

    func setEventHandler(_ handler: @escaping @Sendable (TransportEvent) -> Void) async {}
    func connect(to printer: PrinterID?, timeout: Duration) async throws(ConnectionError) -> PrinterID {
        throw .printerUnavailable
    }
    func findPrinters(for duration: Duration) async throws(ConnectionError) -> [DiscoveredPrinter] {
        try? await Task.sleep(for: duration)
        return [DiscoveredPrinter(id: Self.near, signal: -42), DiscoveredPrinter(id: Self.far, signal: -71)]
    }
    func writeCommand(_ bytes: [UInt8]) async throws(TransportError) {}
    func writeData(_ bytes: [UInt8]) async throws(TransportError) {}
    func maximumWriteLength() async -> Int { 20 }
    func disconnect() async {}
}
#endif
