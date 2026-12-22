import Foundation
import Testing
@testable import MXW01Kit

@MainActor
@Suite("Telling printer models apart")
struct PrinterModelTests {
    let transport = FakePrinter()
    let book = PrinterBook.forTests()
    let raster = PrintRaster(TestPattern.make())
    let pink = PrinterID("pink-id-00AA")

    func makeController() -> PrinterController {
        PrinterController(transport: transport, book: book, timings: .fast, retryDelay: .milliseconds(5), maxConnectAttempts: 2)
    }

    @Test("The model comes from the name the printer gives itself",
          arguments: [("MXW01", PrinterModel.mxw01), ("MXW01-1234", .mxw01), ("PD01", .pd01), ("PD01-9", .pd01)])
    func known(name: (String, PrinterModel)) {
        #expect(PrinterModel(advertisedName: name.0) == name.1)
    }

    @Test("Other names aren't mistaken for a printer we can drive", arguments: ["GB03", "XPD01", "MX10", ""])
    func unknown(name: String) {
        #expect(PrinterModel(advertisedName: name) == nil)
    }

    @Test("Find labels each printer with its real model, or its own name if unsupported")
    func labels() {
        #expect(DiscoveredPrinter(id: pink, name: "PD01", signal: nil).label == "PD01 · 00AA")
        #expect(DiscoveredPrinter(id: pink, name: "GB03", signal: nil).label == "GB03 · 00AA")
        #expect(DiscoveredPrinter(id: pink, name: nil, signal: nil).label == "Unnamed · 00AA")
        #expect(DiscoveredPrinter(id: pink, name: "PD01", signal: nil).isSupported)
        #expect(!DiscoveredPrinter(id: pink, name: "GB03", signal: nil).isSupported)
        #expect(!DiscoveredPrinter(id: pink, name: nil, signal: nil).isSupported)
    }

    @Test("A name that arrives in a later sighting is kept")
    func nameKept() {
        var scan = PrinterScan()
        scan.saw(pink, name: nil, signal: -50)
        scan.saw(pink, name: "PD01", signal: -50)
        scan.saw(pink, name: nil, signal: -40)
        #expect(scan.results == [DiscoveredPrinter(id: pink, name: "PD01", signal: -40)])
    }

    @Test("A PD01 is saved as one, and suggested names use its model")
    func savedWithModel() {
        #expect(book.suggestedName(for: .pd01) == "PD01")
        book.add(pink, name: "", model: .pd01)
        #expect(book.printers == [SavedPrinter(id: pink, name: "PD01", model: .pd01)])
        #expect(book.suggestedName(for: .pd01) == "PD01 2")
        #expect(book.suggestedName(for: .mxw01) == "MXW01")
    }

    @Test("Given the PD01 was saved as an MXW01, when Find sees it, then its model is corrected and its name kept")
    func correctedByFind() async {
        book.add(pink, name: "Pink", model: .mxw01)
        book.add(PrinterID("x"), name: "Other", model: .mxw01)
        await transport.update { $0.nearby = [DiscoveredPrinter(id: PrinterID("pink-id-00AA"), name: "PD01", signal: -40)] }
        await makeController().find()
        #expect(book.printer(pink) == SavedPrinter(id: pink, name: "Pink", model: .pd01))
        #expect(book.active?.name == "Other")
    }

    @Test("Given the PD01 was saved as an MXW01, when it connects, then its model is corrected and it gets PD01 commands")
    func correctedByConnecting() async {
        book.add(pink, name: "Pink", model: .mxw01)
        let pd01 = FakePD01()
        let controller = PrinterController(transport: pd01, book: book, timings: .fast)
        await controller.print(raster, intensity: 50)
        #expect(controller.job == .finished(.completed))
        #expect(book.active == SavedPrinter(id: pink, name: "Pink", model: .pd01))
        #expect(await pd01.stream.starts(with: [0x51, 0x78]))
    }

    @Test("Given a printer gives no name when it connects, then its saved model is used")
    func namelessUsesSaved() async {
        book.add(pink, name: "Pink", model: .pd01)
        let pd01 = FakePD01()
        await pd01.update { $0.name = nil }
        let controller = PrinterController(transport: pd01, book: book, timings: .fast)
        await controller.print(raster, intensity: 50)
        #expect(controller.job == .finished(.completed))
    }

    @Test("Given no printer is saved and the first found is a PD01, then it is saved as a PD01")
    func firstFound() async {
        let controller = PrinterController(transport: FakePD01(), book: book, timings: .fast)
        await controller.print(raster, intensity: 50)
        #expect(book.active?.model == .pd01)
        #expect(book.active?.name == "PD01")
    }

    @Test("Given a saved printer turns out to be a model we can't drive, then nothing is sent, it is let go, and the app says so")
    func unsupported() async {
        book.add(pink, name: "Pink", model: .mxw01)
        await transport.update { $0.name = "GB03" }
        let controller = makeController()
        await controller.print(raster, intensity: 50)
        #expect(controller.job == .failed(.connection(.unsupportedModel("GB03"))))
        #expect(PrintError.connection(.unsupportedModel("GB03")).message == "Pocket Printer can't print to this model (GB03) yet.")
        #expect(await transport.writes.isEmpty)
        #expect(await transport.isConnected == false)
        #expect(controller.connection == .disconnected)
    }

    @Test("An MXW01 still gets MXW01 commands")
    func mxw01Unchanged() async {
        let controller = makeController()
        await controller.print(raster, intensity: 50)
        #expect(await transport.commandIDs == [0xA2, 0xA1, 0xA9, 0xAD])
        #expect(await transport.dataSent == raster.bytes)
    }
}
