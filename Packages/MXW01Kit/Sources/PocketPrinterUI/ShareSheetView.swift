import MXW01Kit
import SwiftUI

/// The print sheet shown from the share menu: preview, style, darkness and Print.
public struct ShareSheetView: View {
    @Bindable var flow: ShareSheetFlow
    let close: () -> Void

    /// `close` is called when the user taps Cancel or Done, or after a print has finished.
    public init(flow: ShareSheetFlow, close: @escaping () -> Void) {
        self.flow = flow
        self.close = close
    }

    private var hasImage: Bool { flow.composer.source != .testPattern }

    public var body: some View {
        NavigationStack {
            Form {
                if flow.printers.active != nil {
                    Section { PrintingToRow(printer: flow.printer) }
                }

                Section {
                    if hasImage {
                        PicturePreview(composer: flow.composer)
                    } else if flow.composer.isLoading {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    }
                } footer: {
                    if let error = flow.composer.errorMessage {
                        Text(error).foregroundStyle(.red)
                    } else if let notice = flow.composer.notice {
                        Text(notice)
                    }
                }

                Section {
                    Picker("Style", selection: $flow.mode) {
                        ForEach(DitherMode.allCases, id: \.self) { Text($0.label) }
                    }
                    .accessibilityIdentifier("stylePicker")
                    Toggle("Turn Landscape to Fit", isOn: rotate)
                }

                Section { ToneControls(tone: $flow.tone) }

                Section {
                    Slider(value: intensity, in: Darkness.sliderRange, step: 1) {
                        Text("Darkness")
                    }
                    .accessibilityIdentifier("darknessSlider")
                    LabeledContent("Darkness", value: "\(flow.intensity)")
                } footer: {
                    Text(Darkness.explanation)
                }
            }
            // Always in view, however tall the preview is.
            .safeAreaInset(edge: .bottom) { JobStatusBar(printer: flow.printer) }
            .navigationTitle("Pocket Printer")
            #if !os(macOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isFinished ? "Done" : "Cancel", action: close)
                        .disabled(!flow.canDismiss)
                }
                PrintToolbarItem(isEnabled: hasImage && !flow.printer.isBusy && !flow.composer.isLoading) {
                    Task { await flow.print() }
                }
            }
        }
        .printerPrompt(flow.printer)
        .onChange(of: flow.shouldClose) { _, shouldClose in
            if shouldClose { close() }
        }
    }

    private var isFinished: Bool {
        if case .finished = flow.printer.job { true } else { false }
    }

    private var rotate: Binding<Bool> {
        Binding(get: { flow.composer.rotatesLandscape },
                set: { rotates in Task { await flow.setRotatesLandscape(rotates) } })
    }

    private var intensity: Binding<Double> {
        Binding(get: { Double(flow.intensity) }, set: { flow.intensity = Darkness.clamped(Int($0)) })
    }
}
