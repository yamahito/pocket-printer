import MXW01Kit

extension PrinterController.Connection {
    public var label: String {
        switch self {
        case .disconnected: "Not connected"
        case .connecting: "Connecting…"
        case .connected: "Connected"
        }
    }
}

extension PrinterController.Prompt {
    public var title: String {
        switch self {
        case .switchOn: "Switch on your printer"
        case .unreachable: "Couldn't reach the printer"
        case .bluetooth(.bluetoothOff): "Bluetooth is off"
        case .bluetooth: "Bluetooth isn't available"
        }
    }

    public var message: String {
        switch self {
        case .switchOn:
            "Pocket Printer can't find your MXW01. Switch it on, or disconnect it from your other device. Printing will start as soon as it's found."
        case .unreachable:
            "Check the printer is switched on, charged, nearby, and not connected to another device."
        case .bluetooth(let error):
            PrintError.connection(error).message
        }
    }
}

extension PrinterController.Job {
    public var label: String {
        switch self {
        case .idle: "Ready to print."
        case .waitingForPrinter(let attempt, let total): "Looking for the printer (attempt \(attempt + 1) of \(total))…"
        case .printing: "Printing…"
        case .finished(.completed): "Printed."
        case .finished(.completedWithoutConfirmation): "Sent, but the printer didn't confirm it finished."
        case .failed(let error): error.message
        }
    }

    public var isFailure: Bool {
        if case .failed = self { true } else { false }
    }
}
