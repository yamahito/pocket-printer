import Foundation
import Observation

/// The kinds of printer the app can drive. Stored with each saved printer.
public enum PrinterModel: String, Codable, Sendable {
    case mxw01 = "MXW01"
}

public struct SavedPrinter: Identifiable, Hashable, Codable, Sendable {
    public let id: PrinterID
    public var name: String
    public var model: PrinterModel

    public init(id: PrinterID, name: String, model: PrinterModel = .mxw01) {
        self.id = id
        self.name = name
        self.model = model
    }
}

/// The saved printers and which one is active, shared by the app and the share sheet.
@MainActor
@Observable
public final class PrinterBook {
    private enum Key {
        static let printers = "savedPrinters"
        static let active = "activePrinterID"
        /// Where versions before the printer list remembered their one printer.
        static let legacy = "lastPrinterID"
    }

    /// Every key this class writes.
    static let keys: Set<String> = [Key.printers, Key.active]

    public private(set) var printers: [SavedPrinter] = []
    private var activeID: PrinterID?

    public var active: SavedPrinter? {
        printers.first { $0.id == activeID } ?? printers.first
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        if defaults.data(forKey: Key.printers) == nil, let legacy = defaults.string(forKey: Key.legacy) {
            printers = [SavedPrinter(id: PrinterID(legacy), name: PrinterModel.mxw01.rawValue)]
            activeID = PrinterID(legacy)
            save()
        }
        reload()
    }

    /// Picks up changes made by the app or share sheet in the meantime.
    public func reload() {
        let saved = defaults.data(forKey: Key.printers)
            .flatMap { try? JSONDecoder().decode([SavedPrinter].self, from: $0) } ?? []
        let active = defaults.string(forKey: Key.active).map(PrinterID.init)
        if saved != printers { printers = saved }
        if active != activeID { activeID = active }
    }

    /// What a new printer is called unless another name is typed.
    public var suggestedName: String {
        let base = PrinterModel.mxw01.rawValue
        let names = Set(printers.map(\.name))
        if !names.contains(base) { return base }
        return (2...).lazy.map { "\(base) \($0)" }.first { !names.contains($0) }!
    }

    /// Saves a printer and makes it the active one.
    public func add(_ id: PrinterID, name: String) {
        change {
            let name = trimmed(name) ?? suggestedName
            if let index = index(of: id) {
                printers[index].name = name
            } else {
                printers.append(SavedPrinter(id: id, name: name))
            }
            activeID = id
        }
    }

    public func activate(_ id: PrinterID) {
        change { if index(of: id) != nil { activeID = id } }
    }

    public func rename(_ id: PrinterID, to name: String) {
        change {
            guard let index = index(of: id), let name = trimmed(name) else { return }
            printers[index].name = name
        }
    }

    public func remove(_ id: PrinterID) {
        change {
            printers.removeAll { $0.id == id }
            if activeID == id { activeID = printers.first?.id }
        }
    }

    public func printer(_ id: PrinterID) -> SavedPrinter? {
        printers.first { $0.id == id }
    }

    /// Starts from what is stored now, so a change made in the other place isn't undone.
    private func change(_ edit: () -> Void) {
        reload()
        edit()
        save()
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(printers), forKey: Key.printers)
        defaults.set(activeID?.rawValue, forKey: Key.active)
    }

    private func index(of id: PrinterID) -> Int? { printers.firstIndex { $0.id == id } }

    private func trimmed(_ name: String) -> String? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }
}
