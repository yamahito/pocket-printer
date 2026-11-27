#if DEBUG && targetEnvironment(simulator)
import Foundation
import MXW01Kit

/// Pretend printers for UI tests: the simulator has no Bluetooth.
/// Launch with `-demoPrinters` to start with none saved, `-demoTwoSaved` to start with two (with battery readings),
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
            // Kitchen was heard from just now; Study three hours ago, when it was nearly flat.
            book.recordBattery(BatteryReading(percent: 86, isLow: false, seen: Date()), for: DemoTransport.near)
            book.recordBattery(
                BatteryReading(percent: 15, isLow: false, seen: Date().addingTimeInterval(-(3 * 60 + 5) * 60)), for: DemoTransport.far)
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

/// Finds four printers, none of which answers.
private final class DemoTransport: PrinterTransport {
    static let near = PrinterID("3B0C7D52-1111-4B5C-9F00-0000000A11CE")
    static let far = PrinterID("3B0C7D52-2222-4B5C-9F00-00000000B0BB")

    func setEventHandler(_ handler: @escaping @Sendable (TransportEvent) -> Void) async {}
    func connect(to printer: PrinterID?, timeout: Duration) async throws(ConnectionError) -> ConnectedPrinter {
        throw .printerUnavailable
    }
    func findPrinters(for duration: Duration) async throws(ConnectionError) -> [DiscoveredPrinter] {
        try? await Task.sleep(for: duration)
        return [
            DiscoveredPrinter(id: Self.near, name: "MXW01", signal: -42),
            DiscoveredPrinter(id: Self.far, name: "MXW01", signal: -71),
            DiscoveredPrinter(id: PrinterID("3B0C7D52-3333-4B5C-9F00-00000000CAFE"), name: "PD01", signal: -75),
            DiscoveredPrinter(id: PrinterID("3B0C7D52-4444-4B5C-9F00-00000000D00D"), name: "GB03", signal: -80),
        ]
    }
    func writeCommand(_ bytes: [UInt8]) async throws(TransportError) {}
    func writeCommandStream(_ bytes: [UInt8]) async throws(TransportError) {}
    func writeData(_ bytes: [UInt8]) async throws(TransportError) {}
    func maximumWriteLength() async -> Int { 20 }
    func disconnect() async {}
}
#endif
