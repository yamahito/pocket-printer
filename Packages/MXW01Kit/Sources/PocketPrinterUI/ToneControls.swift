import MXW01Kit
import SwiftUI

/// Brightness and contrast sliders, with a button to put both back to 0.
public struct ToneControls: View {
    @Binding var tone: Tone

    public init(tone: Binding<Tone>) {
        _tone = tone
    }

    public var body: some View {
        slider("Brightness", value: tone.brightness, id: "brightnessSlider") {
            tone = Tone(brightness: $0, contrast: tone.contrast)
        }
        slider("Contrast", value: tone.contrast, id: "contrastSlider") {
            tone = Tone(brightness: tone.brightness, contrast: $0)
        }
        Button("Reset Brightness and Contrast") { tone = Tone() }
            .disabled(tone == Tone())
            .accessibilityIdentifier("resetTone")
    }

    @ViewBuilder
    private func slider(_ name: String, value: Int, id: String, set: @escaping (Int) -> Void) -> some View {
        LabeledContent(name, value: value > 0 ? "+\(value)" : "\(value)")
        Slider(value: Binding(get: { Double(value) }, set: { set(Int($0.rounded())) }),
               in: Double(Tone.range.lowerBound)...Double(Tone.range.upperBound), step: 5) {
            Text(name)
        }
        .accessibilityValue("\(value)")
        .accessibilityIdentifier(id)
    }
}
