import Testing
@testable import MXW01Kit

@MainActor
@Suite("Asking for paper")
struct OutOfPaperPromptTests {
    let printer = FakePrinter()
    let raster = PrintRaster(TestPattern.make())
    let noPaper = NotificationTests.statusPacket(flag: 1, errorCode: 1)

    func makeController(transport: any PrinterTransport) -> PrinterController {
        let book = PrinterBook.forTests()
        book.add(PrinterID("p"), name: "Pink", model: .mxw01)
        return PrinterController(transport: transport, book: book, timings: .fast, idleTimeout: .seconds(60))
    }

    @Test("Given the ticked MXW01 has no paper, when I print, then a dialogue asks for paper, naming the printer")
    func mxw01() async {
        await printer.update { $0.statusReply = noPaper }
        let controller = makeController(transport: printer)
        await controller.print(raster, intensity: 0x5D)
        #expect(controller.prompt == .outOfPaper(printer: "Pink"))
        #expect(controller.promptTitle == "Out of paper")
    }

    @Test("Given the ticked PD01 has no paper, when I print, then the same dialogue appears")
    func pd01() async {
        let pd01 = FakePD01()
        await pd01.update { $0.hasNoPaper = true }
        let controller = makeController(transport: pd01)
        await controller.print(raster, intensity: 0x5D)
        #expect(controller.prompt == .outOfPaper(printer: "Pink"))
    }

    @Test("Given the dialogue, when I put paper in and tap Try Again, then the same picture prints with the same settings")
    func tryAgain() async {
        await printer.update { $0.statusReply = noPaper }
        let controller = makeController(transport: printer)
        await controller.print(raster, intensity: 0x42)
        await printer.update { $0.statusReply = NotificationTests.statusPacket() }
        controller.dismissPrompt()
        await controller.retry()
        #expect(controller.prompt == nil)
        #expect(controller.job == .finished(.completed))
        #expect(await printer.dataSent == raster.bytes)
        #expect(await printer.writes.contains(.command(Command.setIntensity(0x42).bytes)))
    }

    @Test("Given the dialogue, when I tap Try Again with still no paper, then the dialogue comes back")
    func stillNoPaper() async {
        await printer.update { $0.statusReply = noPaper }
        let controller = makeController(transport: printer)
        await controller.print(raster, intensity: 0x5D)
        controller.dismissPrompt()
        await controller.retry()
        #expect(controller.prompt == .outOfPaper(printer: "Pink"))
    }

    @Test("Given the dialogue, when I tap Cancel, then nothing prints, no error is left and the printer is let go")
    func cancel() async {
        await printer.update { $0.statusReply = noPaper }
        let controller = makeController(transport: printer)
        await controller.print(raster, intensity: 0x5D)
        await controller.cancelPrint()
        #expect(controller.prompt == nil)
        #expect(controller.job == .idle)
        #expect(controller.connection == .disconnected)
        #expect(await !printer.isConnected)
        #expect(await printer.dataSent.isEmpty)
    }

    @Test("Given the paper runs out part-way on a PD01, then the dialogue appears rather than Printed")
    func runsOut() async {
        let pd01 = FakePD01()
        await pd01.update { $0.runsOutOfPaper = true }
        let controller = makeController(transport: pd01)
        await controller.print(raster, intensity: 0x5D)
        #expect(controller.prompt == .outOfPaper(printer: "Pink"))
    }
}
