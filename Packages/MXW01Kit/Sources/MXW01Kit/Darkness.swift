/// How hot the print head runs. On a real MXW01, 20 prints pale grey and 100 solid black, while
/// 0 and 255 both look solid black. Other values are untested, so the app keeps to 1–100.
public enum Darkness {
    public static let range: ClosedRange<UInt8> = 1...100

    /// The nearest value the printer responds to.
    public static func clamped(_ value: Int) -> UInt8 {
        UInt8(min(max(value, Int(range.lowerBound)), Int(range.upperBound)))
    }
}
