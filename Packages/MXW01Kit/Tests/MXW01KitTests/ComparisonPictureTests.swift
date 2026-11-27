import Foundation
import Testing
@testable import MXW01Kit

@MainActor
@Suite("Comparing styles on paper")
struct ComparisonPictureTests {
    func rows(_ image: MonochromeImage, _ range: Range<Int>) -> [Bool] {
        range.flatMap { y in (0..<MonochromeImage.width).map { image[$0, y] } }
    }

    @Test("The comparison picture shows the gradient and the ball-and-block picture in the given style",
          arguments: DitherMode.allCases)
    func showsBothParts(mode: DitherMode) {
        let image = ComparisonPicture.make(mode: mode, tone: Tone())
        #expect(rows(image, ComparisonPicture.gradientRows) == Dither.apply(mode, to: ComparisonPicture.gradient))
        #expect(rows(image, ComparisonPicture.pictureRows) == Dither.apply(mode, to: ComparisonPicture.picture))
        #expect(rows(image, ComparisonPicture.labelRows).contains(true))
    }

    @Test("Its label says the style, brightness and contrast",
          arguments: [(DitherMode.atkinson, Tone(brightness: 10, contrast: -5), "Crisp · brightness +10 · contrast -5"),
                      (.floydSteinberg, Tone(), "Photo · brightness 0 · contrast 0")])
    func label(mode: DitherMode, tone: Tone, expected: String) {
        #expect(ComparisonPicture.label(mode: mode, tone: tone) == expected)
    }

    @Test("Given the longest label, then it fits inside the paper, clear of the edges", arguments: DitherMode.allCases)
    func longestLabelFits(mode: DitherMode) {
        let image = ComparisonPicture.make(mode: mode, tone: Tone(brightness: -100, contrast: -100))
        for y in ComparisonPicture.labelRows {
            #expect((0..<4).allSatisfy { !image[$0, y] && !image[383 - $0, y] })
        }
    }

    @Test("Given any style, brightness and contrast, then the label prints whole, not cut short",
          arguments: DitherMode.allCases)
    func labelIsWhole(mode: DitherMode) {
        for brightness in stride(from: -100, through: 100, by: 5) {
            for contrast in stride(from: -100, through: 100, by: 5) {
                let label = ComparisonPicture.label(mode: mode, tone: Tone(brightness: brightness, contrast: contrast))
                #expect(StripText.fits(label, size: ComparisonPicture.labelSize, minimumSize: ComparisonPicture.labelMinimumSize), "\(label)")
            }
        }
    }

    @Test("When brightness or contrast change, then the picture and its label follow")
    func follows() {
        let first = ComparisonPicture.make(mode: .floydSteinberg, tone: Tone())
        let second = ComparisonPicture.make(mode: .floydSteinberg, tone: Tone(brightness: 30))
        let third = ComparisonPicture.make(mode: .floydSteinberg, tone: Tone(brightness: 30, contrast: 30))
        for (a, b) in [(first, second), (second, third)] {
            #expect(rows(a, ComparisonPicture.labelRows) != rows(b, ComparisonPicture.labelRows))
            #expect(rows(a, ComparisonPicture.pictureRows) != rows(b, ComparisonPicture.pictureRows))
        }
        #expect(third.height == first.height)
    }

    @Test("Every style comes once, in menu order, each with the same brightness and contrast, with blank paper between")
    func everyStyle() {
        let tone = Tone(brightness: 25, contrast: -10)
        let strip = ComparisonPicture.everyStyle(tone: tone)
        let one = ComparisonPicture.make(mode: .floydSteinberg, tone: tone).height
        let step = one + ComparisonPicture.styleGap
        #expect(strip.height == DitherMode.allCases.count * step - ComparisonPicture.styleGap)
        for (index, mode) in DitherMode.allCases.enumerated() {
            let part = ComparisonPicture.make(mode: mode, tone: tone)
            let top = index * step
            #expect(rows(strip, top..<(top + one)) == rows(part, 0..<one), "\(mode)")
            if index > 0 {
                #expect(!rows(strip, (top - ComparisonPicture.styleGap)..<top).contains(true))
            }
        }
    }
}
