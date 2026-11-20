import MXW01Kit
import SwiftUI

struct ContentView: View {
    let printer: PrinterController
    @AppStorage("intensity") private var intensity = 0x5D
    private let pattern = TestPattern.make()

    var body: some View {
        NavigationStack {
            Form {
                Section("Printer") {
                    LabeledContent("Connection", value: printer.connection.label)
                    Text(printer.job.label)
                        .foregroundStyle(printer.job.isFailure ? .red : .primary)
                        .accessibilityIdentifier("jobStatus")
                }

                Section("Preview") {
                    MonochromePreview(image: pattern)
                }

                Section {
                    Slider(value: intensityBinding, in: 0...255, step: 1) {
                        Text("Darkness")
                    }
                    LabeledContent("Darkness", value: "\(intensity)")
                } header: {
                    Text("Darkness")
                } footer: {
                    Text("93 is the usual setting. Higher is darker but slower and hotter.")
                }

                Section {
                    Button {
                        Task { await printer.print(PrintRaster(pattern), intensity: UInt8(intensity)) }
                    } label: {
                        Label("Print Test Pattern", systemImage: "printer")
                    }
                    .disabled(printer.isBusy)
                }
            }
            .navigationTitle("Pocket Printer")
        }
    }

    private var intensityBinding: Binding<Double> {
        Binding(get: { Double(intensity) }, set: { intensity = Int($0) })
    }
}

/// Shows a 1-bit image the way it will come out of the printer.
struct MonochromePreview: View {
    let image: MonochromeImage

    var body: some View {
        if let cgImage = image.cgImage {
            Image(decorative: cgImage, scale: 1)
                .interpolation(.none)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .background(.white)
                .accessibilityLabel("Print preview")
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

extension PrinterController.Connection {
    var label: String {
        switch self {
        case .disconnected: "Not connected"
        case .connecting: "Connecting…"
        case .connected: "Connected"
        }
    }
}

extension PrinterController.Job {
    var label: String {
        switch self {
        case .idle: "Ready to print."
        case .waitingForPrinter(let attempt, let total): "Printer busy or not responding. Retrying (\(attempt) of \(total))…"
        case .printing: "Printing…"
        case .finished(.completed): "Printed."
        case .finished(.completedWithoutConfirmation): "Sent, but the printer didn't confirm it finished."
        case .failed(let error): error.message
        }
    }

    var isFailure: Bool {
        if case .failed = self { true } else { false }
    }
}

#Preview {
    ContentView(printer: PrinterController(transport: PreviewTransport(), memory: PreviewMemory()))
}

private final class PreviewTransport: PrinterTransport {
    func setEventHandler(_ handler: @escaping @Sendable (TransportEvent) -> Void) async {}
    func connect(to printer: PrinterID?) async throws(ConnectionError) -> PrinterID { throw .printerNotFound }
    func writeCommand(_ bytes: [UInt8]) async throws(TransportError) {}
    func writeData(_ bytes: [UInt8]) async throws(TransportError) {}
    func maximumWriteLength() async -> Int { 20 }
    func disconnect() async {}
}

private final class PreviewMemory: PrinterMemory {
    var lastPrinter: PrinterID?
}
