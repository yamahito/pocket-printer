import MXW01Kit

extension Darkness {
    /// The darkness slider's range: only values the printer responds to.
    public static let sliderRange = Double(range.lowerBound)...Double(range.upperBound)

    public static let explanation = "1 is palest and 100 is darkest. 93 is the usual setting; darker prints are slower and run hotter."
}
