import MXW01Kit
import SwiftUI

/// What the printer is doing, kept in view at the bottom of the screen.
public struct JobStatusBar: View {
    let printer: PrinterController

    public init(printer: PrinterController) {
        self.printer = printer
    }

    public var body: some View {
        Text(printer.job.label)
            .font(.footnote)
            .foregroundStyle(printer.job.isFailure ? .red : .secondary)
            .accessibilityIdentifier("jobStatus")
            .frame(maxWidth: .infinity)
            .padding()
            .background(.bar)
    }
}
