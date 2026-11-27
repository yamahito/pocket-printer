import Foundation
import MXW01Kit
import SwiftUI

/// A small battery icon and percentage, for after a printer's name. Red when low or under 20%,
/// greyed out once the reading is over an hour old, and nothing at all if there's no reading.
public struct BatteryBadge: View {
    let reading: BatteryReading?

    public init(_ reading: BatteryReading?) {
        self.reading = reading
    }

    public var body: some View {
        if let reading, reading.isShown {
            // Redrawn each minute, so it greys out by itself.
            TimelineView(.periodic(from: .now, by: 60)) { context in
                let stale = reading.isStale(at: context.date)
                HStack(spacing: 2) {
                    Image(systemName: Self.symbol(for: reading))
                    Text(reading.percent.map { "\($0)%" } ?? "Low")
                        .monospacedDigit()
                }
                .font(.caption)
                .foregroundStyle(stale ? AnyShapeStyle(.tertiary)
                                 : reading.isWorrying ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Self.spoken(reading, at: context.date) ?? "")
                .accessibilityIdentifier("battery")
            }
        }
    }

    /// "Battery 86%" or "Battery low", then "last seen 3 hours ago" once it's old; nil if there's nothing to say.
    public static func spoken(_ reading: BatteryReading?, at now: Date = Date()) -> String? {
        guard let reading, reading.isShown else { return nil }
        let level = reading.percent.map { "Battery \($0)%" } ?? "Battery low"
        guard reading.isStale(at: now) else { return level }
        return "\(level), last seen \(reading.seen.formatted(.relative(presentation: .named)))"
    }

    static func symbol(for reading: BatteryReading) -> String {
        switch reading.percent ?? 0 {
        case 88...: "battery.100percent"
        case 63...: "battery.75percent"
        case 38...: "battery.50percent"
        case 13...: "battery.25percent"
        default: "battery.0percent"
        }
    }
}

/// "Last seen 3 hours ago", for the Printers screen, once a battery reading is over an hour old.
public struct BatteryLastSeen: View {
    let reading: BatteryReading?

    public init(_ reading: BatteryReading?) {
        self.reading = reading
    }

    public var body: some View {
        if let reading, reading.isShown {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                if reading.isStale(at: context.date) {
                    Text("Last seen \(reading.seen.formatted(.relative(presentation: .named)))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
