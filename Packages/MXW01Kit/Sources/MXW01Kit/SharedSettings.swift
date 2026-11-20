import Foundation

/// Darkness, print style and the remembered printer, shared by the app and the share sheet
/// through the App Group. Only these settings are stored there — never images.
@MainActor
public final class SharedSettings: PrinterMemory {
    public static let appGroup = "group.com.yamahito.PocketPrinter"

    private enum Key {
        static let intensity = "intensity"
        static let ditherMode = "ditherMode"
        static let lastPrinter = "lastPrinterID"
    }

    /// Every key this class writes.
    static let keys: Set<String> = [Key.intensity, Key.ditherMode, Key.lastPrinter]

    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// The App Group's settings, or this app's own if the group isn't available.
    public static func appGroupSettings() -> SharedSettings {
        SharedSettings(defaults: UserDefaults(suiteName: appGroup) ?? .standard)
    }

    public var intensity: UInt8 {
        get { (defaults.object(forKey: Key.intensity) as? Int).map { UInt8(clamping: $0) } ?? 0x5D }
        set { defaults.set(Int(newValue), forKey: Key.intensity) }
    }

    public var ditherMode: DitherMode {
        get { defaults.string(forKey: Key.ditherMode).flatMap(DitherMode.init(rawValue:)) ?? .floydSteinberg }
        set { defaults.set(newValue.rawValue, forKey: Key.ditherMode) }
    }

    public var lastPrinter: PrinterID? {
        get { defaults.string(forKey: Key.lastPrinter).map(PrinterID.init) }
        set { defaults.set(newValue?.rawValue, forKey: Key.lastPrinter) }
    }
}
