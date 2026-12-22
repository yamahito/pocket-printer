/// A short strip with a printer's name, to see which printer is which.
public enum IdentifyStrip {
    public static func make(_ name: String) -> MonochromeImage {
        MonochromeImage(StripText.draw(name, size: 56, minimumSize: 22, height: 112), mode: .threshold)
    }
}
