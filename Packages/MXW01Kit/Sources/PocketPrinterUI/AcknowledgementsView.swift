import SwiftUI
import MXW01Kit

/// Credits the projects the printer protocols come from, with their licence notices.
public struct AcknowledgementsView: View {
    public init() {}

    public var body: some View {
        List {
            Section {
                Text("Pocket Printer talks to printers using what these open-source projects found out. Thank you to their authors.")
            }
            ForEach(Acknowledgement.all) { credit in
                Section {
                    LabeledContent("Used for", value: credit.usedFor)
                    LabeledContent("By", value: credit.authors)
                    Link(credit.url.absoluteString, destination: credit.url)
                    // The row's identifier goes on its label: on the DisclosureGroup
                    // itself it would also replace the notice's identifier.
                    DisclosureGroup {
                        Text(credit.notice)
                            .font(.footnote)
                            .textSelection(.enabled)
                            .accessibilityIdentifier("notice-\(credit.project)")
                    } label: {
                        Text(credit.licence)
                            .accessibilityIdentifier("licence-\(credit.project)")
                    }
                } header: {
                    Text(credit.project)
                }
            }
        }
        .navigationTitle("Acknowledgements")
    }
}
