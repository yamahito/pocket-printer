import Foundation

/// A printer seen nearby.
public struct DiscoveredPrinter: Identifiable, Hashable, Sendable {
    public let id: PrinterID
    /// Signal strength in dBm; nearer zero is closer. `nil` if it couldn't be read.
    public let signal: Int?

    public init(id: PrinterID, signal: Int?) {
        self.id = id
        self.signal = signal
    }

    /// Every MXW01 advertises the same name, so the end of the identifier tells them apart.
    public var label: String {
        "\(PrinterModel.mxw01.rawValue) · \(id.rawValue.suffix(4).uppercased())"
    }
}

/// Collects sightings during a scan.
public struct PrinterScan: Sendable {
    /// What CoreBluetooth reports when it has no reading.
    private static let noReading = 127
    private var signals: [PrinterID: Int?] = [:]

    public init() {}

    public mutating func saw(_ id: PrinterID, signal: Int) {
        if signal != Self.noReading {
            signals[id] = .some(signal)
        } else if signals[id] == nil {
            signals.updateValue(nil, forKey: id)
        }
    }

    /// Closest first.
    public var results: [DiscoveredPrinter] {
        signals.map { DiscoveredPrinter(id: $0.key, signal: $0.value) }.sorted {
            ($0.signal ?? .min, $1.id.rawValue) > ($1.signal ?? .min, $0.id.rawValue)
        }
    }
}
