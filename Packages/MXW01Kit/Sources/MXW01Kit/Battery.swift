import Foundation

/// A printer's battery, as it last reported it.
public struct BatteryReading: Codable, Hashable, Sendable {
    /// A percentage, if the model gives one. The MXW01 does; the PD01 doesn't, as far as we know.
    public let percent: Int?
    /// The printer says its battery is low.
    public let isLow: Bool
    public let seen: Date

    /// After this long without a fresh reading, it's shown greyed out.
    public static let freshFor: TimeInterval = 60 * 60
    /// Below this percentage, it's shown in red.
    public static let worryingBelow = 20

    public init(percent: Int?, isLow: Bool, seen: Date) {
        self.percent = percent
        self.isLow = isLow
        self.seen = seen
    }

    public func isStale(at now: Date) -> Bool {
        now.timeIntervalSince(seen) > Self.freshFor
    }

    /// Low, or under 20%.
    public var isWorrying: Bool {
        isLow || percent.map { $0 < Self.worryingBelow } == true
    }

    /// Whether there's anything worth showing: a percentage, or a warning.
    public var isShown: Bool { percent != nil || isLow }
}

/// What one status reply says about the battery, before it's given a time.
struct BatteryObservation: Equatable, Sendable {
    var percent: Int?
    var isLow: Bool

    /// From an MXW01 get-status reply: byte 3 is the percentage, and error code 8 means low.
    static func mxw01(statusPayload payload: [UInt8]) -> BatteryObservation? {
        guard payload.count >= 8 else { return nil }
        let percent = Int(payload[3])
        return BatteryObservation(
            percent: (0...100).contains(percent) ? percent : nil,
            isLow: payload[6] != 0 && payload[7] == 8)
    }

    /// From a PD01 state reply. Only a low flag (`08` in the first byte), from other cat printers' notes,
    /// not yet seen on ours. See docs/PD01-protocol.md.
    static func pd01(statePayload payload: [UInt8]) -> BatteryObservation? {
        guard let flags = payload.first else { return nil }
        return BatteryObservation(percent: nil, isLow: flags & 0x08 != 0)
    }
}
