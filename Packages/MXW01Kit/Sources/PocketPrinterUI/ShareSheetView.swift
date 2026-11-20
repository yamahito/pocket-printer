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
                Section {
                    if flow.composer.isLoading {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    } else if hasImage {
                        MonochromePreview(image: flow.composer.preview)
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
                    Slider(value: intensity, in: 0...255, step: 1) {
                        Text("Darkness")
                    }
                    LabeledContent("Darkness", value: "\(flow.intensity)")
                } footer: {
                    Text("93 is the usual darkness. Higher is darker but slower and hotter.")
                }

                Section {
                    Button {
                        Task { await flow.print() }
                    } label: {
                        Label("Print", systemImage: "printer")
                    }
                    .accessibilityIdentifier("printButton")
                    .disabled(!hasImage || flow.printer.isBusy || flow.composer.isLoading)
                } footer: {
                    Text(flow.printer.job.label)
                        .foregroundStyle(flow.printer.job.isFailure ? .red : .secondary)
                        .accessibilityIdentifier("jobStatus")
                }
            }
            .navigationTitle("Pocket Printer")
            #if !os(macOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isFinished ? "Done" : "Cancel", action: close)
                        .disabled(!flow.canDismiss)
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

    private var intensity: Binding<Double> {
        Binding(get: { Double(flow.intensity) }, set: { flow.intensity = UInt8($0) })
    }
}
