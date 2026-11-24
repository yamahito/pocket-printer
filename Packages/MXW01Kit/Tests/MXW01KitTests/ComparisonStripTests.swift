import Testing
@testable import MXW01Kit

@Suite("Dithering to shades")
struct ShadePaletteTests {
    static let ramp = GreyImage(width: 256, height: 64, pixels: (0..<256 * 64).map { UInt8($0 % 256) })

    @Test("Given any grey, when it is prepared with the measured or the three-shade palette, then shades 1 to 6 are never used",
          arguments: [ShadePalette.measured, .threeShades])
    func skipsShadesThatDoNotShow(palette: ShadePalette) {
        let used = Set(Dither.apply(palette, to: Self.ramp))
        #expect(used.isDisjoint(with: 1...6))
        #expect(used == Set(palette.entries.map(\.shade)))
    }

    @Test("Given a light grey, when it is prepared, then it is a mix of white and a shade that shows",
          arguments: [ShadePalette.measured, .threeShades])
    func lightGreyIsDithered(palette: ShadePalette) {
        let light = GreyImage(width: 64, height: 64, pixels: Array(repeating: 240, count: 64 * 64))
        let used = Set(Dither.apply(palette, to: light))
        #expect(used == [0, palette.entries[1].shade])
    }

    @Test("Pure black and white stay pure", arguments: [ShadePalette.measured, .threeShades, .even])
    func pure(palette: ShadePalette) {
        func all(_ grey: UInt8) -> Set<UInt8> {
            Set(Dither.apply(palette, to: GreyImage(width: 16, height: 16, pixels: Array(repeating: grey, count: 256))))
        }
        #expect(all(255) == [0])
        #expect(all(0) == [15])
    }

    @Test("The shades average out to the grey asked for, by how dark each one prints",
          arguments: [ShadePalette.measured, .threeShades, .even], [UInt8(40), 100, 170, 235])
    func averages(palette: ShadePalette, grey: UInt8) {
        let image = GreyImage(width: 128, height: 128, pixels: Array(repeating: grey, count: 128 * 128))
        let looks = Dictionary(uniqueKeysWithValues: palette.entries.map { ($0.shade, Double($0.grey)) })
        let shades = Dither.apply(palette, to: image)
        let mean = shades.reduce(0.0) { $0 + looks[$1]! } / Double(shades.count)
        #expect(abs(mean - Double(grey)) < 3)
    }

    @Test("Palettes run from white to black, darker with each shade", arguments: [ShadePalette.measured, .threeShades, .even])
    func ordered(palette: ShadePalette) {
        let entries = palette.entries
        #expect(entries.first?.shade == 0 && entries.first?.grey == 255)
        #expect(entries.last?.shade == 15 && entries.last?.grey == 0)
        #expect(zip(entries, entries.dropFirst()).allSatisfy { $0.shade < $1.shade && $0.grey > $1.grey })
    }
}

@Suite("Comparison strip")
struct ComparisonStripTests {
    let strip = ComparisonStrip.make()
    typealias Strip = ComparisonStrip

    func rows(_ ys: Range<Int>, _ xs: Range<Int> = 0..<384) -> [UInt8] { ys.flatMap { y in xs.map { strip[$0, y] } } }

    @Test("The same gradient and picture appear as A (Photo style), B (measured shades) and C (three shades)")
    func sections() {
        let gradient = Strip.gradient, picture = Strip.picture
        for (section, render) in zip(Strip.sections, [
            { (grey: GreyImage) in Dither.apply(.floydSteinberg, to: grey).map { $0 ? UInt8(15) : 0 } },
            { Dither.apply(ShadePalette.measured, to: $0) },
            { Dither.apply(ShadePalette.threeShades, to: $0) },
        ]) {
            #expect(rows(section.gradient) == render(gradient))
            #expect(rows(section.picture) == render(picture))
        }
        #expect(Strip.sections.map(\.name) == ["A", "B", "C"])
    }

    @Test("Each section has a label in solid black")
    func labels() {
        for section in Strip.sections {
            let label = rows(section.label, 0..<Strip.patchColumns.lowerBound)
            #expect(Set(label) == [0, 15])
        }
    }

    @Test("The same patch of shade 13 appears at the top, in the middle and at the bottom")
    func heatPatches() {
        for patch in Strip.patches {
            #expect(rows(patch, Strip.patchColumns).allSatisfy { $0 == 13 })
        }
        #expect(Set(Strip.patches.map(\.count)).count == 1)
        let middle = Double(strip.height) / 2
        #expect(Strip.patches.count >= 3)
        #expect(Strip.patches.first!.upperBound < strip.height / 8)
        #expect(Strip.patches.last!.lowerBound > strip.height * 7 / 8)
        #expect(Strip.patches.contains { abs(Double($0.lowerBound) - middle) < Double(strip.height) / 5 })
    }

    @Test("The picture has light, middle and dark tones")
    func tones() {
        let pixels = Strip.picture.pixels
        #expect(pixels.contains { $0 > 225 })
        #expect(pixels.contains { (110...150).contains($0) })
        #expect(pixels.contains { $0 < 30 })
    }
}
