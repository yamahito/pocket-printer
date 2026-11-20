import MXW01Kit
import SwiftUI

extension View {
    /// The switch-on, unreachable and Bluetooth dialogues for `printer`.
    public func printerPrompt(_ printer: PrinterController) -> some View {
        modifier(PrinterPromptModifier(printer: printer))
    }
}

private struct PrinterPromptModifier: ViewModifier {
    let printer: PrinterController

    func body(content: Content) -> some View {
        content.alert(printer.prompt?.title ?? "", isPresented: isShowing, presenting: printer.prompt) { prompt in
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
    }

    /// Any button closes the dialogue: Cancel during the switch-on prompt stops trying;
    /// otherwise it just clears the failure. Try Again then starts the job again.
    private var isShowing: Binding<Bool> {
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
}
