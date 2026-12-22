import Foundation

/// A printer seen nearby.
public struct DiscoveredPrinter: Identifiable, Hashable, Sendable {
    public let id: PrinterID
    /// The name the printer gives itself, such as MXW01.
    public let name: String?
    /// Signal strength in dBm; nearer zero is closer. `nil` if it couldn't be read.
    public let signal: Int?

    public init(id: PrinterID, name: String?, signal: Int?) {
        self.id = id
        self.name = name
        self.signal = signal
    }

    public var model: PrinterModel? { name.flatMap(PrinterModel.init(advertisedName:)) }
    public var isSupported: Bool { model != nil }

    /// Printers of one model share a name, so the end of the identifier tells them apart.
    public var label: String {
        "\(model?.rawValue ?? name ?? "Unnamed") · \(id.rawValue.suffix(4).uppercased())"
    }
}

/// Collects sightings during a scan.
public struct PrinterScan: Sendable {
    /// What CoreBluetooth reports when it has no reading.
    private static let noReading = 127
    private var sightings: [PrinterID: (name: String?, signal: Int?)] = [:]

    public init() {}

    public mutating func saw(_ id: PrinterID, name: String?, signal: Int) {
        let earlier = sightings[id]
        sightings[id] = (name ?? earlier?.name, signal == Self.noReading ? earlier?.signal : signal)
    }

    /// Closest first.
    public var results: [DiscoveredPrinter] {
        sightings.map { DiscoveredPrinter(id: $0.key, name: $0.value.name, signal: $0.value.signal) }.sorted {
            ($0.signal ?? .min, $1.id.rawValue) > ($1.signal ?? .min, $0.id.rawValue)
        }
    }
}
