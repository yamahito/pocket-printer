/// How hot the print head runs. A real MXW01 only responds between 1 (pale grey) and 100 (solid
/// black); 0 and values above 100 print as dark as 100, so the app never sends them.
public enum Darkness {
    public static let range: ClosedRange<UInt8> = 1...100

    /// The nearest value the printer responds to.
    public static func clamped(_ value: Int) -> UInt8 {
        UInt8(min(max(value, Int(range.lowerBound)), Int(range.upperBound)))
    }
}
