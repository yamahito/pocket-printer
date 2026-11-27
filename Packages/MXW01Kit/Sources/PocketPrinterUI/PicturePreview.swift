import MXW01Kit
import SwiftUI

/// The print preview, with a button to turn the chosen picture, or a hint until one is chosen.
public struct PicturePreview: View {
    let composer: PrintComposer

    public init(composer: PrintComposer) {
        self.composer = composer
    }

    public var body: some View {
        if composer.hasChosenPicture || composer.isLoading {
            preview
        } else {
            Text("Choose a photo or file to print.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 88)
                .accessibilityIdentifier("previewHint")
        }
    }

    private var preview: some View {
        // The old preview stays while a new one is prepared, so the screen doesn't jump.
        MonochromePreview(image: composer.preview)
            .opacity(composer.isLoading ? 0.4 : 1)
            .overlay { if composer.isLoading { ProgressView() } }
            .overlay(alignment: .topTrailing) {
                if composer.hasChosenPicture {
                    Button {
                        Task { await composer.turn() }
                    } label: {
                        Label("Rotate", systemImage: "rotate.right")
                            .labelStyle(.iconOnly)
                            .font(.headline)
                            .frame(width: 44, height: 44)
                            .background(.regularMaterial, in: .circle)
                            .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .padding(8)
                    .accessibilityIdentifier("rotateButton")
                }
            }
    }
}

/// Print, for the top bar, so it's always in reach however tall the preview is.
public struct PrintToolbarItem: ToolbarContent {
    let isEnabled: Bool
    let action: () -> Void

    public init(isEnabled: Bool, action: @escaping () -> Void) {
        self.isEnabled = isEnabled
        self.action = action
    }

    public var body: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button("Print", action: action)
                .accessibilityIdentifier("printButton")
                .disabled(!isEnabled)
        }
    }
}
