/// Identifies a printer between launches (the CoreBluetooth peripheral identifier).
public struct PrinterID: Hashable, Codable, Sendable {
    public let rawValue: String
    public init(_ rawValue: String) { self.rawValue = rawValue }
}

public enum ConnectionError: Error, Equatable, Sendable {
    case bluetoothOff
    case bluetoothUnauthorized
    case bluetoothUnsupported
    /// No MXW01 was found nearby.
    case printerNotFound
    /// A known printer did not accept the connection: switched off, or connected to another device.
    case printerUnavailable
    /// Connected, but the expected services or characteristics are missing.
    case notAnMXW01
}

public enum TransportError: Error, Equatable, Sendable {
    case disconnected
}

public enum TransportEvent: Equatable, Sendable {
    case notification([UInt8])
    case disconnected
}

/// The link to a printer. The app uses CoreBluetooth; tests use a fake printer.
public protocol PrinterTransport: AnyObject, Sendable {
    /// Receives notifications from AE02 and unexpected disconnections.
    func setEventHandler(_ handler: @escaping @Sendable (TransportEvent) -> Void) async
    /// Connects to `printer` and no other, or to the first MXW01 found if `nil`, giving up after `timeout`.
    /// Returns the printer connected to.
    func connect(to printer: PrinterID?, timeout: Duration) async throws(ConnectionError) -> PrinterID
    /// Looks for nearby printers for `duration` and returns them, closest first.
    func findPrinters(for duration: Duration) async throws(ConnectionError) -> [DiscoveredPrinter]
    /// Writes to the control characteristic (AE01).
    func writeCommand(_ bytes: [UInt8]) async throws(TransportError)
    /// Writes to the data characteristic (AE03).
    func writeData(_ bytes: [UInt8]) async throws(TransportError)
    /// The most bytes one write can carry on the current connection.
    func maximumWriteLength() async -> Int
    func disconnect() async
}
