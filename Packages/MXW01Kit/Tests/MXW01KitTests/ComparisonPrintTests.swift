import Testing
@testable import MXW01Kit

@Suite("Dithering to shades")
struct ShadePaletteTests {
    static let ramp = GreyImage(width: 256, height: 64, pixels: (0..<256 * 64).map { UInt8($0 % 256) })

    @Test("Given any grey, when it is prepared with the three-shade palette, then shades 1 to 6 are never used")
    func skipsShadesThatDoNotShow() {
        let palette = ShadePalette.threeShades
        let used = Set(Dither.apply(palette, to: Self.ramp))
        #expect(used.isDisjoint(with: 1...6))
        #expect(used == Set(palette.entries.map(\.shade)))
    }

    @Test("Given a light grey, when it is prepared, then it is a mix of white and a shade that shows")
    func lightGreyIsDithered() {
        let palette = ShadePalette.threeShades
        let light = GreyImage(width: 64, height: 64, pixels: Array(repeating: 240, count: 64 * 64))
        let used = Set(Dither.apply(palette, to: light))
        #expect(used == [0, palette.entries[1].shade])
    }

    @Test("Pure black and white stay pure", arguments: [ShadePalette.threeShades, .even])
    func pure(palette: ShadePalette) {
        func all(_ grey: UInt8) -> Set<UInt8> {
            Set(Dither.apply(palette, to: GreyImage(width: 16, height: 16, pixels: Array(repeating: grey, count: 256))))
        }
        #expect(all(255) == [0])
        #expect(all(0) == [15])
    }

    @Test("The shades average out to the grey asked for, by how dark each one prints",
          arguments: [ShadePalette.threeShades, .even], [UInt8(40), 100, 170, 235])
    func averages(palette: ShadePalette, grey: UInt8) {
        let image = GreyImage(width: 128, height: 128, pixels: Array(repeating: grey, count: 128 * 128))
        let looks = Dictionary(uniqueKeysWithValues: palette.entries.map { ($0.shade, Double($0.grey)) })
        let shades = Dither.apply(palette, to: image)
        let mean = shades.reduce(0.0) { $0 + looks[$1]! } / Double(shades.count)
        #expect(abs(mean - Double(grey)) < 3)
    }

    @Test("Palettes run from white to black, darker with each shade", arguments: [ShadePalette.threeShades, .even])
    func ordered(palette: ShadePalette) {
        let entries = palette.entries
        #expect(entries.first?.shade == 0 && entries.first?.grey == 255)
        #expect(entries.last?.shade == 15 && entries.last?.grey == 0)
        #expect(zip(entries, entries.dropFirst()).allSatisfy { $0.shade < $1.shade && $0.grey > $1.grey })
    }
}

@MainActor
@Suite("Comparison prints")
struct ComparisonPrintTests {
    typealias Comparison = ComparisonPrint

    @Test("Given I choose 1-bit or C, when I print, then it is a job of its own, in that mode", arguments: [
        (Comparison.oneBit, PrintMode.monochrome), (.threeShades, .greyscale),
    ])
    func ownJob(example: (print: Comparison, mode: PrintMode)) async {
        let printer = FakePrinter()
        let controller = PrinterController(transport: printer, book: .forTests(), timings: .fast)
        let composer = PrintComposer()
        composer.useComparison(example.print)
        #expect(composer.preview == example.print.make())
        #expect(!composer.hasPicture)
        await controller.print(composer.raster, intensity: 93)
        let request = Command.printRequest(lineCount: UInt16(composer.preview.height), mode: example.mode)
        #expect(await printer.writes.contains(.command(request.bytes)))
        #expect(await printer.dataSent == composer.raster.bytes)
    }

    @Test("The gradient and picture are in the same place on both prints, each in its own rendering")
    func sameLayout() {
        let oneBit = Comparison.oneBit.make().grey, shades = Comparison.threeShades.make().grey
        #expect(oneBit.height == shades.height)
        func rows(_ image: GreyImage, _ ys: Range<Int>) -> [UInt8] { ys.flatMap { y in (0..<384).map { image[$0, y] } } }
        for (source, ys) in [(Comparison.gradient, Comparison.gradientRows), (Comparison.picture, Comparison.pictureRows)] {
            #expect(rows(oneBit, ys) == Dither.apply(DitherMode.floydSteinberg, to: source).map { $0 ? 0 : 255 })
            #expect(rows(shades, ys) == Dither.apply(ShadePalette.threeShades, to: source).map { 255 - $0 * 17 })
        }
    }

    @Test("Each says which it is, in solid black, with nothing else but the gradient and picture")
    func labels() {
        func label(_ print: Comparison) -> [UInt8] {
            let image = print.make().grey
            return Comparison.labelRows.flatMap { y in (0..<384).map { image[$0, y] } }
        }
        #expect(Set(label(.oneBit)) == [0, 255])
        #expect(Set(label(.threeShades)) == [0, 255])
        #expect(label(.oneBit) != label(.threeShades))
        for print in Comparison.allCases {
            let image = print.make().grey
            for y in 0..<image.height where ![Comparison.labelRows, Comparison.gradientRows, Comparison.pictureRows].contains(where: { $0.contains(y) }) {
                #expect((0..<384).allSatisfy { image[$0, y] == 255 })
            }
        }
    }

    @Test("The picture has light, middle and dark tones")
    func tones() {
        let pixels = Comparison.picture.pixels
        #expect(pixels.contains { $0 > 225 })
        #expect(pixels.contains { (110...150).contains($0) })
        #expect(pixels.contains { $0 < 30 })
    }
}
