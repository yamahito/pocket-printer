import CoreBluetooth
import Foundation
import MXW01Kit
import os

private let log = Logger(subsystem: "PocketPrinter", category: "Bluetooth")

private extension Collection<UInt8> {
    var hex: String { map { String(format: "%02X", $0) }.joined(separator: " ") }
}

private extension Duration {
    var inSeconds: Double { Double(components.seconds) + Double(components.attoseconds) / 1e18 }
}

/// The real link to an MXW01 over Bluetooth LE.
///
/// All CoreBluetooth state lives on one serial queue. Each async method hops onto that queue and
/// waits for the matching delegate callback (or a timeout).
public final class BluetoothPrinterTransport: NSObject, PrinterTransport, @unchecked Sendable {
    // CBUUID is immutable once created, so sharing these is safe.
    nonisolated(unsafe) static let serviceUUIDs = [CBUUID(string: "AE30"), CBUUID(string: "AF30")]
    nonisolated(unsafe) static let controlUUID = CBUUID(string: "AE01")
    nonisolated(unsafe) static let notifyUUID = CBUUID(string: "AE02")
    nonisolated(unsafe) static let dataUUID = CBUUID(string: "AE03")

    public struct Timeouts: Sendable {
        public var powerOn: TimeInterval = 5
        public var setup: TimeInterval = 5
        public init() {}
    }

    private enum Step { case powerOn, scan, connect, services, characteristics, notifications }

    private let queue = DispatchQueue(label: "PocketPrinter.Bluetooth")
    private let timeouts: Timeouts

    // Everything below is only touched on `queue`.
    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var control: CBCharacteristic?
    private var notify: CBCharacteristic?
    private var data: CBCharacteristic?
    private var handler: (@Sendable (TransportEvent) -> Void)?
    private var disconnectRequested = false
    /// The only printer a connect may use; nil accepts the first MXW01 seen.
    private var wanted: UUID?
    /// How many devices that aren't printers Find saw: none at all means the scan itself isn't working.
    private var otherDevices: Set<UUID> = []
    /// Sightings, while finding printers.
    private var scan: PrinterScan?
    /// Every printer we have asked to connect to, so none is left connected by mistake.
    private var attempted: [UUID: CBPeripheral] = [:]
    /// Held so that a printer just found can be connected to.
    private var seen: [UUID: CBPeripheral] = [:]

    private var pendingStep: Step?
    private var pendingContinuation: CheckedContinuation<Void, Error>?
    private var pendingToken = 0

    private var queuedWrites: [(Data, CBCharacteristic, CheckedContinuation<Void, Error>)] = []
    private var responseWaiters: [CheckedContinuation<Void, Error>] = []

    public init(timeouts: Timeouts = Timeouts()) {
        self.timeouts = timeouts
        super.init()
    }

    // MARK: PrinterTransport

    public func setEventHandler(_ handler: @escaping @Sendable (TransportEvent) -> Void) async {
        await withCheckedContinuation { continuation in
            queue.async {
                self.handler = handler
                continuation.resume()
            }
        }
    }

    public func connect(to printer: PrinterID?, timeout: Duration) async throws(ConnectionError) -> ConnectedPrinter {
        let seconds = timeout.inSeconds
        do {
            try await powerOn()
            // Let go of any other printer first, and wait, so its goodbye can't be taken for this one's.
            await disconnect()

            let foundKnownPrinter = await onQueue { () -> Bool in
                self.wanted = printer.flatMap { UUID(uuidString: $0.rawValue) }
                guard let uuid = self.wanted,
                      let known = self.seen[uuid] ?? self.central?.retrievePeripherals(withIdentifiers: [uuid]).first
                else { return false }
                self.peripheral = known
                return true
            }
            if !foundKnownPrinter {
                if printer != nil, await onQueue({ self.wanted == nil }) { throw ConnectionError.printerNotFound }
                do {
                    try await run(.scan, timeout: seconds, timeoutError: ConnectionError.printerNotFound) {
                        self.central?.scanForPeripherals(withServices: nil)
                    }
                } catch {
                    await onQueue { self.central?.stopScan() }
                    throw error
                }
            }

            do {
                try await run(.connect, timeout: seconds, timeoutError: ConnectionError.printerUnavailable) {
                    self.disconnectRequested = false
                    self.peripheral?.delegate = self
                    self.attempted[self.peripheral!.identifier] = self.peripheral
                    self.central?.connect(self.peripheral!)
                }
            } catch {
                await onQueue { self.cancelConnection() }
                throw error
            }

            do {
                try await run(.services, timeout: timeouts.setup, timeoutError: ConnectionError.notAnMXW01) {
                    self.peripheral?.discoverServices(Self.serviceUUIDs)
                }
                try await run(.characteristics, timeout: timeouts.setup, timeoutError: ConnectionError.notAnMXW01) {
                    guard let service = self.peripheral?.services?.first(where: { Self.serviceUUIDs.contains($0.uuid) }) else {
                        self.finish(.characteristics, ConnectionError.notAnMXW01)
                        return
                    }
                    self.peripheral?.discoverCharacteristics([Self.controlUUID, Self.notifyUUID, Self.dataUUID], for: service)
                }
                try await run(.notifications, timeout: timeouts.setup, timeoutError: ConnectionError.notAnMXW01) {
                    self.peripheral?.setNotifyValue(true, for: self.notify!)
                }
            } catch {
                await onQueue { self.cancelConnection() }
                throw error
            }

            return await onQueue {
                let peripheral = self.peripheral!
                log.notice("Ready; max write \(peripheral.maximumWriteValueLength(for: .withoutResponse))")
                return ConnectedPrinter(id: PrinterID(peripheral.identifier.uuidString), name: peripheral.name)
            }
        } catch let error as ConnectionError {
            throw error
        } catch {
            throw .printerUnavailable
        }
    }

    public func findPrinters(for duration: Duration) async throws(ConnectionError) -> [DiscoveredPrinter] {
        do {
            try await powerOn()
        } catch let error as ConnectionError {
            throw error
        } catch {
            throw .bluetoothOff
        }
        await onQueue {
            log.notice("Find: starting; still held: \(self.held.map { $0.name ?? "unnamed" }.joined(separator: ", "), privacy: .public)")
            self.scan = PrinterScan()
            self.otherDevices = []
            // Repeated sightings keep the signal strength up to date.
            self.central?.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        }
        try? await Task.sleep(for: duration)
        return await onQueue {
            self.central?.stopScan()
            defer { self.scan = nil }
            let results = self.scan?.results ?? []
            log.notice("Find: \(results.map { "\($0.label) \($0.signal.map(String.init) ?? "?")" }.joined(separator: "; "), privacy: .public); \(self.otherDevices.count) other devices seen")
            return results
        }
    }

    private func powerOn() async throws {
        try await run(.powerOn, timeout: timeouts.powerOn, timeoutError: ConnectionError.bluetoothOff) {
            if self.central == nil {
                // Creating the manager triggers the Bluetooth permission prompt on first use.
                self.central = CBCentralManager(delegate: self, queue: self.queue)
            } else {
                self.evaluate(self.central!.state)
            }
        }
    }

    public func writeCommand(_ bytes: [UInt8]) async throws(TransportError) {
        log.notice("→ AE01 \(bytes.hex, privacy: .public)")
        try await write(bytes) { $0.control }
    }

    public func writeCommandStream(_ bytes: [UInt8]) async throws(TransportError) {
        try await write(bytes) { $0.control }  // not logged: there is one for every row
    }

    public func writeData(_ bytes: [UInt8]) async throws(TransportError) {
        try await write(bytes) { $0.data }
    }

    public func maximumWriteLength() async -> Int {
        await onQueue { self.peripheral?.maximumWriteValueLength(for: .withoutResponse) ?? 20 }
    }

    public func disconnect() async {
        await onQueue { self.cancelConnection() }
        // It only advertises again once the link has really closed.
        for _ in 0..<40 {
            guard await onQueue({ !self.held.isEmpty }) else { return }
            try? await Task.sleep(for: .milliseconds(50))
        }
        log.notice("A printer hasn't disconnected after 2 seconds")
    }

    // MARK: Helpers (queue)

    private func onQueue<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: work()) }
        }
    }

    /// Starts a step on the queue and waits until its delegate callback calls `finish`, or the timeout passes.
    private func run(_ step: Step, timeout: TimeInterval, timeoutError: Error, start: @escaping @Sendable () -> Void) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                self.pendingToken += 1
                let token = self.pendingToken
                self.pendingStep = step
                self.pendingContinuation = continuation
                self.queue.asyncAfter(deadline: .now() + timeout) {
                    if self.pendingToken == token { self.finish(step, timeoutError) }
                }
                start()
            }
        }
    }

    private func finish(_ step: Step, _ error: Error? = nil) {
        guard pendingStep == step, let continuation = pendingContinuation else { return }
        pendingStep = nil
        pendingContinuation = nil
        pendingToken += 1
        if let error { continuation.resume(throwing: error) } else { continuation.resume() }
    }

    private func failPendingStep(_ error: Error) {
        if let step = pendingStep { finish(step, error) }
    }

    private func cancelConnection() {
        disconnectRequested = true
        central?.stopScan()
        failPendingStep(ConnectionError.printerUnavailable)
        for peripheral in held { central?.cancelPeripheralConnection(peripheral) }
        resetLink()
    }

    private var held: [CBPeripheral] { attempted.values.filter { $0.state != .disconnected } }

    private func resetLink() {
        control = nil
        notify = nil
        data = nil
        let writes = queuedWrites
        let responses = responseWaiters
        queuedWrites = []
        responseWaiters = []
        writes.forEach { $0.2.resume(throwing: TransportError.disconnected) }
        responses.forEach { $0.resume(throwing: TransportError.disconnected) }
    }

    private func write(_ bytes: [UInt8], to characteristic: @escaping @Sendable (BluetoothPrinterTransport) -> CBCharacteristic?) async throws(TransportError) {
        do {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                queue.async {
                    guard let peripheral = self.peripheral, peripheral.state == .connected,
                          let target = characteristic(self) else {
                        continuation.resume(throwing: TransportError.disconnected)
                        return
                    }
                    let value = Data(bytes)
                    if target.properties.contains(.writeWithoutResponse) {
                        // Flow control: only write when CoreBluetooth has room, otherwise queue until it does.
                        if self.queuedWrites.isEmpty && peripheral.canSendWriteWithoutResponse {
                            peripheral.writeValue(value, for: target, type: .withoutResponse)
                            continuation.resume()
                        } else {
                            self.queuedWrites.append((value, target, continuation))
                        }
                    } else {
                        self.responseWaiters.append(continuation)
                        peripheral.writeValue(value, for: target, type: .withResponse)
                    }
                }
            }
        } catch {
            throw .disconnected
        }
    }

    private func evaluate(_ state: CBManagerState) {
        switch state {
        case .poweredOn: finish(.powerOn)
        case .poweredOff: finish(.powerOn, ConnectionError.bluetoothOff)
        case .unauthorized: finish(.powerOn, ConnectionError.bluetoothUnauthorized)
        case .unsupported: finish(.powerOn, ConnectionError.bluetoothUnsupported)
        default: break // .unknown / .resetting: wait for the next update
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension BluetoothPrinterTransport: CBCentralManagerDelegate {
    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        evaluate(central.state)
        if central.state != .poweredOn, peripheral?.state != .connected, control != nil {
            resetLink()
            handler?(.disconnected)
        }
    }

    public func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                               advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let advertisedServices = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        let name = peripheral.name ?? advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let model = name.flatMap(PrinterModel.init(advertisedName:))
        guard model != nil || advertisedServices.contains(where: Self.serviceUUIDs.contains) else {
            if scan != nil { otherDevices.insert(peripheral.identifier) }
            return
        }
        if scan != nil {
            scan?.saw(PrinterID(peripheral.identifier.uuidString), name: name, signal: RSSI.intValue)
            seen[peripheral.identifier] = peripheral
            return
        }
        // Never settle for another printer that happens to be closer.
        // With none chosen, skip printers known to be unsupported.
        guard wanted == peripheral.identifier || (wanted == nil && (model != nil || name == nil)) else { return }
        central.stopScan()
        self.peripheral = peripheral
        finish(.scan)
    }

    public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard peripheral == self.peripheral else {
            central.cancelPeripheralConnection(peripheral)
            return
        }
        log.notice("Connected to \(peripheral.name ?? "unnamed", privacy: .public); max write \(peripheral.maximumWriteValueLength(for: .withoutResponse))")
        finish(.connect)
    }

    public func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard peripheral == self.peripheral else { return }
        finish(.connect, ConnectionError.printerUnavailable)
    }

    public func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        log.notice("Disconnected from \(peripheral.name ?? "unnamed", privacy: .public)")
        // A late goodbye from a printer we have since switched away from says nothing about this one.
        guard peripheral == self.peripheral else { return }
        let wasRequested = disconnectRequested
        failPendingStep(ConnectionError.printerUnavailable)
        resetLink()
        if !wasRequested { handler?(.disconnected) }
    }
}

// MARK: - CBPeripheralDelegate

extension BluetoothPrinterTransport: CBPeripheralDelegate {
    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        let found = peripheral.services?.contains { Self.serviceUUIDs.contains($0.uuid) } ?? false
        finish(.services, found && error == nil ? nil : ConnectionError.notAnMXW01)
    }

    public func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        let characteristics = service.characteristics ?? []
        control = characteristics.first { $0.uuid == Self.controlUUID }
        notify = characteristics.first { $0.uuid == Self.notifyUUID }
        data = characteristics.first { $0.uuid == Self.dataUUID }
        let complete = control != nil && notify != nil && data != nil
        finish(.characteristics, complete && error == nil ? nil : ConnectionError.notAnMXW01)
    }

    public func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard characteristic.uuid == Self.notifyUUID else { return }
        finish(.notifications, characteristic.isNotifying && error == nil ? nil : ConnectionError.notAnMXW01)
    }

    public func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard characteristic.uuid == Self.notifyUUID, let value = characteristic.value else { return }
        log.notice("← AE02 (\(value.count) bytes) \(Array(value).hex, privacy: .public)")
        handler?(.notification(Array(value)))
    }

    public func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        while !queuedWrites.isEmpty && peripheral.canSendWriteWithoutResponse {
            let (value, target, continuation) = queuedWrites.removeFirst()
            peripheral.writeValue(value, for: target, type: .withoutResponse)
            continuation.resume()
        }
    }

    public func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard !responseWaiters.isEmpty else { return }
        let continuation = responseWaiters.removeFirst()
        if error != nil { continuation.resume(throwing: TransportError.disconnected) } else { continuation.resume() }
    }
}
