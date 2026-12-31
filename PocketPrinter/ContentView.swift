import MXW01Kit
import PhotosUI
import PocketPrinterUI
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    let printer: PrinterController
    // Darkness, style, brightness and contrast live in the App Group, so the share sheet uses the same ones.
    @State private var composer = PrintComposer(
        mode: SharedSettings.appGroupSettings().ditherMode,
        tone: SharedSettings.appGroupSettings().tone,
        rotatesLandscape: SharedSettings.appGroupSettings().rotateLandscape)
    @AppStorage("intensity", store: UserDefaults(suiteName: SharedSettings.appGroup)) private var intensity = 0x5D
    @AppStorage("ditherMode", store: UserDefaults(suiteName: SharedSettings.appGroup))
    private var savedMode = DitherMode.floydSteinberg.rawValue
    @AppStorage("brightness", store: UserDefaults(suiteName: SharedSettings.appGroup)) private var brightness = 0
    @AppStorage("contrast", store: UserDefaults(suiteName: SharedSettings.appGroup)) private var contrast = 0
    @AppStorage("rotateLandscape", store: UserDefaults(suiteName: SharedSettings.appGroup))
    private var rotateLandscape = true
    @State private var photoItem: PhotosPickerItem?
    @State private var showingFileImporter = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Printer") {
                    NavigationLink {
                        PrintersView(printer: printer, intensity: Darkness.clamped(intensity))
                    } label: {
                        LabeledContent("Printing to", value: printer.book.active?.name ?? "First one found")
                    }
                    .accessibilityIdentifier("printersLink")
                    LabeledContent("Connection", value: printer.connection.label)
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
                    if composer.source != .comparison {
                        Button {
                            composer.useComparisonPicture()
                        } label: {
                            Label("Use Comparison Picture", systemImage: "circle.lefthalf.filled")
                        }
                        .accessibilityIdentifier("useComparison")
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
                    PicturePreview(composer: composer)
                    if composer.source != .testPattern {
                        Picker("Style", selection: $composer.mode) {
                            ForEach(DitherMode.allCases, id: \.self) { Text($0.label) }
                        }
                        .accessibilityIdentifier("stylePicker")
                    }
                    if composer.hasChosenPicture {
                        Toggle("Turn Landscape to Fit", isOn: $rotateLandscape)
                    }
                    if composer.source != .testPattern {
                        ToneControls(tone: toneBinding)
                    }
                }

                Section {
                    Slider(value: intensityBinding, in: Darkness.sliderRange, step: 1) {
                        Text("Darkness")
                    }
                    .accessibilityIdentifier("darknessSlider")
                    LabeledContent("Darkness", value: "\(Darkness.clamped(intensity))")
                } header: {
                    Text("Darkness")
                } footer: {
                    Text(Darkness.explanation)
                }

                Section("About") {
                    NavigationLink("Acknowledgements") {
                        AcknowledgementsView()
                    }
                    .accessibilityIdentifier("acknowledgementsLink")
                }
            }
            .safeAreaInset(edge: .bottom) { JobStatusBar(printer: printer) }
            .navigationTitle("Pocket Printer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                PrintToolbarItem(isEnabled: !printer.isBusy && !composer.isLoading) {
                    let raster = composer.raster
                    Task { await printer.print(raster, intensity: Darkness.clamped(intensity)) }
                }
            }
        }
        .printerPrompt(printer)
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
        .fileImporter(isPresented: $showingFileImporter, allowedContentTypes: [.image, .pdf]) { result in
            guard case .success(let url) = result else { return }
            let accessing = url.startAccessingSecurityScopedResource()
            let data = try? Data(contentsOf: url)
            if accessing { url.stopAccessingSecurityScopedResource() }
            Task { await composer.load(data ?? Data()) }
        }
        .onChange(of: composer.mode) { _, mode in
            savedMode = mode.rawValue
        }
        .onChange(of: rotateLandscape) { _, rotate in
            // Also follows a change made in the share sheet.
            if rotate != composer.rotatesLandscape { Task { await composer.setRotatesLandscape(rotate) } }
        }
        .onChange(of: [brightness, contrast]) { _, _ in
            // The share sheet may have changed them.
            composer.tone = Tone(brightness: brightness, contrast: contrast)
        }
        .onChange(of: savedMode) { _, saved in
            // The share sheet may have changed the style.
            if let mode = DitherMode(rawValue: saved), mode != composer.mode { composer.mode = mode }
        }
    }

    private var toneBinding: Binding<Tone> {
        Binding(get: { composer.tone }, set: { tone in
            composer.tone = tone
            brightness = tone.brightness
            contrast = tone.contrast
        })
    }

    private var intensityBinding: Binding<Double> {
        // Shows a value saved by an older version (up to 255) as the nearest one the printer responds to.
        Binding(get: { Double(Darkness.clamped(intensity)) }, set: { intensity = Int(Darkness.clamped(Int($0))) })
    }
}

#Preview {
    ContentView(printer: PrinterController(transport: PreviewTransport(), book: PrinterBook(defaults: UserDefaults(suiteName: "preview")!)))
}

private final class PreviewTransport: PrinterTransport {
    func setEventHandler(_ handler: @escaping @Sendable (TransportEvent) -> Void) async {}
    func connect(to printer: PrinterID?, timeout: Duration) async throws(ConnectionError) -> ConnectedPrinter { throw .printerNotFound }
    func findPrinters(for duration: Duration) async throws(ConnectionError) -> [DiscoveredPrinter] { [] }
    func writeCommand(_ bytes: [UInt8]) async throws(TransportError) {}
    func writeCommandStream(_ bytes: [UInt8]) async throws(TransportError) {}
    func writeData(_ bytes: [UInt8]) async throws(TransportError) {}
    func maximumWriteLength() async -> Int { 20 }
    func disconnect() async {}
}
