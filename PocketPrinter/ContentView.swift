import MXW01Kit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    let printer: PrinterController
    @State private var composer = PrintComposer(mode: DitherMode(rawValue: UserDefaults.standard.string(forKey: "ditherMode") ?? "") ?? .floydSteinberg)
    @AppStorage("intensity") private var intensity = 0x5D
    @AppStorage("ditherMode") private var savedMode = DitherMode.floydSteinberg.rawValue
    @State private var photoItem: PhotosPickerItem?
    @State private var showingFileImporter = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Printer") {
                    LabeledContent("Connection", value: printer.connection.label)
                    Text(printer.job.label)
                        .foregroundStyle(printer.job.isFailure ? .red : .primary)
                        .accessibilityIdentifier("jobStatus")
                }

                Section {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label("Choose Photo", systemImage: "photo")
                    }
                    Button {
                        showingFileImporter = true
                    } label: {
                        Label("Choose File", systemImage: "folder")
                    }
                    if composer.source != .testPattern {
                        Button {
                            composer.useTestPattern()
                        } label: {
                            Label("Use Test Pattern", systemImage: "squareshape.split.2x2")
                        }
                    }
                } header: {
                    Text("Image")
                } footer: {
                    if let error = composer.errorMessage {
                        Text(error).foregroundStyle(.red)
                    } else if let notice = composer.notice {
                        Text(notice)
                    }
                }

                Section("Preview") {
                    if composer.isLoading {
                        ProgressView()
                    } else {
                        MonochromePreview(image: composer.preview)
                    }
                    if composer.source != .testPattern {
                        Picker("Style", selection: $composer.mode) {
                            ForEach(DitherMode.allCases, id: \.self) { Text($0.label) }
                        }
                    }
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
                        let raster = composer.raster
                        Task { await printer.print(raster, intensity: UInt8(intensity)) }
                    } label: {
                        Label(composer.source == .testPattern ? "Print Test Pattern" : "Print",
                              systemImage: "printer")
                    }
                    .disabled(printer.isBusy || composer.isLoading)
                }
            }
            .navigationTitle("Pocket Printer")
        }
        .alert(printer.prompt?.title ?? "", isPresented: promptIsShowing, presenting: printer.prompt) { prompt in
            switch prompt {
            case .switchOn:
                Button("Cancel", role: .cancel) {}
            case .unreachable:
                Button("Try Again") { Task { await printer.retry() } }
                Button("Cancel", role: .cancel) {}
            case .bluetooth:
                Button("OK", role: .cancel) {}
            }
        } message: { prompt in
            Text(prompt.message)
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                // Reads the photo's data only; nothing is written to the Photos library.
                if let data = try? await item.loadTransferable(type: Data.self) {
                    await composer.load(data)
                } else {
                    await composer.load(Data())
                }
                photoItem = nil
            }
        }
        .fileImporter(isPresented: $showingFileImporter, allowedContentTypes: [.image]) { result in
            guard case .success(let url) = result else { return }
            let accessing = url.startAccessingSecurityScopedResource()
            let data = try? Data(contentsOf: url)
            if accessing { url.stopAccessingSecurityScopedResource() }
            Task { await composer.load(data ?? Data()) }
        }
        .onChange(of: composer.mode) { _, mode in
            savedMode = mode.rawValue
        }
    }

    /// Any button closes the dialogue: Cancel during the switch-on prompt stops trying;
    /// otherwise it just clears the failure. Try Again then starts the job again.
    private var promptIsShowing: Binding<Bool> {
        Binding(
            get: { printer.prompt != nil },
            set: { showing in
                guard !showing else { return }
                if printer.prompt == .switchOn {
                    printer.cancelConnecting()
                } else {
                    printer.dismissPrompt()
                }
            })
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

extension PrinterController.Prompt {
    var title: String {
        switch self {
        case .switchOn: "Switch on your printer"
        case .unreachable: "Couldn't reach the printer"
        case .bluetooth(.bluetoothOff): "Bluetooth is off"
        case .bluetooth: "Bluetooth isn't available"
        }
    }

    var message: String {
        switch self {
        case .switchOn:
            "Pocket Printer can't find your MXW01. Switch it on, or disconnect it from your other device. Printing will start as soon as it's found."
        case .unreachable:
            "Check the printer is switched on, charged, nearby, and not connected to another device."
        case .bluetooth(let error):
            PrintError.connection(error).message
        }
    }
}

extension PrinterController.Job {
    var label: String {
        switch self {
        case .idle: "Ready to print."
        case .waitingForPrinter(let attempt, let total): "Looking for the printer (attempt \(attempt + 1) of \(total))…"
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
    func connect(to printer: PrinterID?, timeout: Duration) async throws(ConnectionError) -> PrinterID { throw .printerNotFound }
    func writeCommand(_ bytes: [UInt8]) async throws(TransportError) {}
    func writeData(_ bytes: [UInt8]) async throws(TransportError) {}
    func maximumWriteLength() async -> Int { 20 }
    func disconnect() async {}
}

private final class PreviewMemory: PrinterMemory {
    var lastPrinter: PrinterID?
}
