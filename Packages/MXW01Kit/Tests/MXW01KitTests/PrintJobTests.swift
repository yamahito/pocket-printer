import Testing
@testable import MXW01Kit

@Suite("Printing a job")
struct PrintJobTests {
    let printer = FakePrinter()
    let raster = PrintRaster(TestPattern.make())

    func run(intensity: UInt8 = 0x5D, timings: PrintTimings = .fast) async throws -> PrintOutcome {
        let inbox = NotificationInbox()
        await printer.setEventHandler(inbox.handle)
        _ = try await printer.connect(to: nil, timeout: .seconds(1))
        return try await PrintJob(raster: raster, intensity: intensity, timings: timings)
            .run(on: printer, inbox: inbox)
    }

    @Test("Given a connected printer that reports OK, when I print a test pattern, then it sends intensity, status, print request, the image and flush, in that order")
    func happyPathSequence() async throws {
        let outcome = try await run(intensity: 0x5D)

        #expect(outcome == .completed)
        #expect(await printer.writes.first == .command(Command.setIntensity(0x5D).bytes))
        #expect(await printer.commandIDs == [0xA2, 0xA1, 0xA9, 0xAD])
        #expect(await printer.dataSent == raster.bytes)
        #expect(await printer.writes.last == .command(Command.flush.bytes))
    }

    @Test("The printer is only sent darkness from 1 to 100, the range a real MXW01 responds to",
          arguments: [(UInt8(0), UInt8(1)), (1, 1), (20, 20), (100, 100), (101, 100), (255, 100)])
    func darknessIsKeptInRange(darkness: (asked: UInt8, sent: UInt8)) async throws {
        _ = try await run(intensity: darkness.asked)
        #expect(await printer.writes.first == .command(Command.setIntensity(darkness.sent).bytes))
    }

    @Test("The print request carries the padded line count")
    func printRequestLineCount() async throws {
        _ = try await run()
        let writes = await printer.writes
        #expect(writes.contains(.command(Command.printRequest(lineCount: UInt16(raster.lineCount)).bytes)))
    }

    @Test("Image data is sent one 48-byte row per write")
    func chunking() async throws {
        _ = try await run()
        let chunks = await printer.dataWrites
        #expect(chunks.count == raster.lineCount)
        #expect(chunks.allSatisfy { $0.count == 48 })
    }

    @Test("Given the printer reports no paper, when I print, then no image data is sent and the error is out of paper")
    func outOfPaper() async {
        await printer.update { $0.statusReply = NotificationTests.statusPacket(flag: 1, errorCode: 1) }
        await #expect(throws: PrintError.printer(.outOfPaper)) { try await run() }
        #expect(await printer.dataSent.isEmpty)
        #expect(await !printer.commandIDs.contains(0xA9))
    }

    @Test("Given the print request is refused, when I print, then printing stops with the refusal")
    func printRequestRejected() async {
        await printer.update { $0.printRequestReply = 0x01 }
        await #expect(throws: PrintError.printRequestRejected(0x01)) { try await run() }
        #expect(await printer.dataSent.isEmpty)
    }

    @Test("Given the printer never answers the status request, when I print, then it fails with no reply")
    func noStatusReply() async {
        await printer.update { $0.repliesToStatus = false }
        await #expect(throws: PrintError.noReply(.getStatus)) { try await run() }
    }

    @Test("Given the printer disconnects while printing, then the job fails as disconnected")
    func disconnectMidPrint() async {
        await printer.update { $0.disconnectsAfterDataChunks = 10 }
        await #expect(throws: PrintError.disconnected) { try await run() }
    }

    @Test("Given no print-complete notification arrives, then the job finishes unconfirmed rather than failing")
    func missingCompletion() async throws {
        await printer.update { $0.sendsPrintComplete = false }
        #expect(try await run() == .completedWithoutConfirmation)
    }

    @Test("Given the printer replies with the short status layout seen on a real MXW01, when I print, then the job carries on")
    func shortStatusCarriesOn() async throws {
        await printer.update { $0.statusReply = NotificationTests.realShortStatus }
        #expect(try await run() == .completed)
        #expect(await printer.dataSent == raster.bytes)
    }

    @Test("Given the printer accepts at most 20 bytes per write, then the image is split into writes of 20 bytes or fewer, in order")
    func splitsToMaximumWriteLength() async throws {
        await printer.update { $0.maximumWriteLength = 20 }
        _ = try await run()
        let chunks = await printer.dataWrites
        #expect(chunks.allSatisfy { $0.count <= 20 })
        #expect(await printer.dataSent == raster.bytes)
    }

    @Test("Given the real printer reports no paper, when I print, then no image data is sent and the error is out of paper")
    func realNoPaper() async {
        await printer.update { $0.statusReply = NotificationTests.realNoPaperStatus }
        await #expect(throws: PrintError.printer(.outOfPaper)) { try await run() }
        #expect(await printer.dataSent.isEmpty)
    }

    @Test("Given the printer is still starting up, when I print, then the app waits until it is ready and then prints")
    func waitsForStandby() async throws {
        let startingUp = NotificationTests.realStartingUpStatus
        await printer.update { $0.queuedStatusReplies = [startingUp, startingUp] }
        // Plenty of time to become ready, so a busy test machine can't make this fail.
        var timings = PrintTimings.fast
        timings.readyTimeout = .seconds(5)
        #expect(try await run(timings: timings) == .completed)
        #expect(await printer.commandIDs == [0xA2, 0xA1, 0xA1, 0xA1, 0xA9, 0xAD])
        #expect(await printer.dataSent == raster.bytes)
    }

    @Test("Given the printer stays busy, when I print, then the job stops as busy without sending the print request")
    func staysBusy() async {
        await printer.update { $0.statusReply = NotificationTests.realStartingUpStatus }
        await #expect(throws: PrintError.printerBusy) { try await run() }
        #expect(await !printer.commandIDs.contains(0xA9))
        #expect(await printer.dataSent.isEmpty)
    }

    @Test("A busy or refused printer gets a message that suggests trying again")
    func busyMessages() {
        #expect(PrintError.printerBusy.message == "The printer is busy or still starting up. Try again in a moment.")
        #expect(PrintError.printRequestRejected(1).message == "The printer wasn't ready for the job. Try again in a moment.")
    }
}

@Suite("Printing a greyscale job")
struct GreyscaleJobTests {
    let printer = FakePrinter()
    /// Every byte in a row differs from its neighbours, so a lost or reordered one shows.
    let raster: PrintRaster = {
        var image = ShadeImage(height: 100)
        for y in 0..<100 { for x in 0..<ShadeImage.width { image[x, y] = UInt8((x * 7 + x / 16 + y) % 16) } }
        return PrintRaster(image)
    }()

    func run() async throws -> PrintOutcome {
        let inbox = NotificationInbox()
        await printer.setEventHandler(inbox.handle)
        _ = try await printer.connect(to: nil, timeout: .seconds(1))
        return try await PrintJob(raster: raster, intensity: 0x5D, timings: .fast).run(on: printer, inbox: inbox)
    }

    @Test("Given a greyscale job, when it is sent, then the print request uses mode 02 and counts rows")
    func requestMode() async throws {
        #expect(try await run() == .completed)
        #expect(await printer.writes.contains(.command(Command.printRequest(lineCount: 100, mode: .greyscale).bytes)))
        #expect(await printer.dataSent == raster.bytes)
    }

    @Test("Given the printer takes 182 bytes per write, when a row is sent, then it goes as two 96-byte writes")
    func twoWritesPerRow() async throws {
        await printer.update { $0.maximumWriteLength = 182 }
        _ = try await run()
        let writes = await printer.dataWrites
        #expect(writes.count == 200)
        #expect(writes.allSatisfy { $0.count == 96 })
        #expect(await printer.dataSent == raster.bytes)
    }

    @Test("Given a smaller write limit, when a row is sent, then it is split further with nothing lost or reordered", arguments: [20, 64])
    func smallWrites(limit: Int) async throws {
        await printer.update { $0.maximumWriteLength = limit }
        _ = try await run()
        #expect(await printer.dataWrites.allSatisfy { $0.count <= limit })
        #expect(await printer.dataSent == raster.bytes)
    }

    @Test("Given the printer refuses greyscale, when I print, then printing stops with the refusal and no image data is sent")
    func refused() async {
        await printer.update { $0.printRequestReply = 0x01 }
        await #expect(throws: PrintError.printRequestRejected(0x01)) { try await run() }
        #expect(await printer.dataSent.isEmpty)
    }
}
