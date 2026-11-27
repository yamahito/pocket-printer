import MXW01Kit
import SwiftUI

/// The saved printers, and finding more.
public struct PrintersView: View {
    let printer: PrinterController
    let intensity: UInt8
    @Binding var tone: Tone
    @State private var naming: Naming?
    @State private var typedName = ""
    @State private var removing: SavedPrinter?

    private enum Naming {
        case adding(PrinterID, PrinterModel), renaming(PrinterID)
    }

    /// `intensity` is the darkness for Identify and test prints; `tone` is the shared brightness and contrast,
    /// used by Print Style Comparison.
    public init(printer: PrinterController, intensity: UInt8, tone: Binding<Tone>) {
        self.printer = printer
        self.intensity = intensity
        _tone = tone
    }

    private var book: PrinterBook { printer.book }

    public var body: some View {
        Form {
            Section {
                ForEach(book.printers) { saved in savedRow(saved) }
            } header: {
                Text("My printers")
            } footer: {
                Text(book.printers.isEmpty
                     ? "None yet. Find one below, or just print: the first printer found is saved."
                     : "Printing goes only to the ticked printer.")
            }

            Section {
                Button {
                    Task { await printer.find() }
                } label: {
                    HStack {
                        Label("Find Printers", systemImage: "magnifyingglass")
                        Spacer()
                        if printer.isFinding { ProgressView() }
                    }
                }
                .disabled(printer.isBusy)
                .accessibilityIdentifier("findPrinters")
                ForEach(printer.found) { found in foundRow(found) }
            } header: {
                Text("Nearby")
            } footer: {
                if let error = printer.findError {
                    Text(PrintError.connection(error).message).foregroundStyle(.red)
                } else if printer.foundNothing {
                    Text("No printers found. Check they're switched on, nearby and not in use by another device. If you're controlling this iPhone from a Mac, unlock it and try on the iPhone itself.")
                } else {
                    Text("Closest first. A printer in use by another device can't be found. Identify prints a short strip with the printer's name.")
                }
            }

            if !book.printers.isEmpty {
                Section {
                    ToneControls(tone: $tone)
                } header: {
                    Text("Style comparison")
                } footer: {
                    Text("Print Style Comparison, in a printer's options, prints one picture in every style with this brightness and contrast. They're the same as on the main screen.")
                }
            }
        }
        .safeAreaInset(edge: .bottom) { JobStatusBar(printer: printer) }
        .navigationTitle("Printers")
        #if !os(macOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .alert(namingTitle, isPresented: isNaming) {
            TextField("Name", text: $typedName)
            Button("Cancel", role: .cancel) {}
            Button("Save", action: saveName)
        }
        .confirmationDialog("Remove \(removing?.name ?? "")?", isPresented: isRemoving, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let removing { book.remove(removing.id) }
            }
        }
    }

    private func savedRow(_ saved: SavedPrinter) -> some View {
        HStack {
            Button {
                Task { await printer.activate(saved.id) }
            } label: {
                HStack {
                    Image(systemName: "checkmark")
                        .opacity(saved.id == book.active?.id ? 1 : 0)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading) {
                        HStack(spacing: 6) {
                            Text(saved.name).foregroundStyle(.primary)
                            BatteryBadge(book.battery(for: saved.id))
                        }
                        Text(saved.model.rawValue).font(.footnote).foregroundStyle(.secondary)
                        BatteryLastSeen(book.battery(for: saved.id))
                    }
                    Spacer()
                }
                .contentShape(.rect)
            }
            .accessibilityLabel(saved.name)
            .accessibilityValue([saved.model.rawValue, BatteryBadge.spoken(book.battery(for: saved.id))]
                .compactMap { $0 }.joined(separator: ", "))
            .accessibilityAddTraits(saved.id == book.active?.id ? .isSelected : [])
            Menu {
                Button("Identify", systemImage: "printer") { identify(saved.id, saved.name) }
                    .disabled(printer.isBusy)
                Button("Print Test Pattern", systemImage: "squareshape.split.2x2") {
                    Task { await printer.printTestPattern(on: saved.id, name: saved.name, intensity: intensity) }
                }
                .disabled(printer.isBusy)
                Button("Print Style Comparison", systemImage: "circle.lefthalf.filled") {
                    Task { await printer.printStyleComparison(on: saved.id, name: saved.name, tone: tone, intensity: intensity) }
                }
                .disabled(printer.isBusy)
                Button("Rename", systemImage: "pencil") {
                    typedName = saved.name
                    naming = .renaming(saved.id)
                }
                Button("Remove", systemImage: "trash", role: .destructive) { removing = saved }
            } label: {
                Label("Options for \(saved.name)", systemImage: "ellipsis.circle")
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 44, minHeight: 32)
            }
        }
        .buttonStyle(.borderless)
    }

    private func foundRow(_ found: DiscoveredPrinter) -> some View {
        let saved = book.printer(found.id)
        let name = saved?.name ?? found.label
        return HStack {
            VStack(alignment: .leading) {
                Text(name)
                Text(found.signal.map { "Signal \($0) dBm" } ?? "Signal unknown")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if found.isSupported {
                Button("Identify") { identify(found.id, name) }
                    .disabled(printer.isBusy)
            }
            if !found.isSupported {
                Text("Not supported").foregroundStyle(.secondary)
            } else if saved != nil {
                Text("Added").foregroundStyle(.secondary)
            } else if let model = found.model {
                Button("Add") {
                    typedName = book.suggestedName(for: model)
                    naming = .adding(found.id, model)
                }
            }
        }
        .buttonStyle(.bordered)
    }

    private func identify(_ id: PrinterID, _ name: String) {
        Task { await printer.identify(id, name: name, intensity: intensity) }
    }

    private var namingTitle: String {
        if case .renaming = naming { "Rename printer" } else { "Name this printer" }
    }

    private func saveName() {
        switch naming {
        case .adding(let id, let model): book.add(id, name: typedName, model: model)
        case .renaming(let id): book.rename(id, to: typedName)
        case nil: break
        }
    }

    private var isNaming: Binding<Bool> {
        Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })
    }

    private var isRemoving: Binding<Bool> {
        Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })
    }
}

/// Says where printing will go, with a menu to switch when there is a choice.
public struct PrintingToRow: View {
    let printer: PrinterController

    public init(printer: PrinterController) {
        self.printer = printer
    }

    public var body: some View {
        let book = printer.book
        if let active = book.active {
            if book.printers.count > 1 {
                HStack {
                    Picker("Printing to", selection: Binding(get: { active.id }, set: { id in
                        Task { await printer.activate(id) }
                    })) {
                        ForEach(book.printers) { Text($0.name).tag($0.id) }
                    }
                    .disabled(printer.isBusy)
                    .accessibilityIdentifier("printingTo")
                    BatteryBadge(book.battery(for: active.id))
                }
            } else {
                LabeledContent("Printing to") {
                    HStack(spacing: 6) {
                        Text(active.name)
                        BatteryBadge(book.battery(for: active.id))
                    }
                }
                .accessibilityIdentifier("printingTo")
            }
        }
    }
}
