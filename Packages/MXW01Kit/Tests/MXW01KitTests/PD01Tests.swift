import Testing
@testable import MXW01Kit

@Suite("Printing on a PD01")
struct PD01Tests {
    let printer = FakePD01()
    let raster = PrintRaster(TestPattern.make())

    func run(intensity: UInt8 = 93, timings: PrintTimings = .fast) async throws -> PrintOutcome {
        let inbox = NotificationInbox()
        await printer.setEventHandler(inbox.handle)
        _ = try await printer.connect(to: nil, timeout: .seconds(1))
        return try await PD01Job(raster: raster, intensity: intensity, timings: timings).run(on: printer, inbox: inbox)
    }

    @Test("Commands match the documented frames")
    func frames() {
        #expect(PD01Command.state.bytes == [0x51, 0x78, 0xA3, 0, 1, 0, 0, 0, 0xFF])
        #expect(PD01Command.quality.bytes == [0x51, 0x78, 0xA4, 0, 1, 0, 0x32, 0x9E, 0xFF])
        #expect(PD01Command.energy(12000).bytes == [0x51, 0x78, 0xAF, 0, 2, 0, 0xE0, 0x2E, 0x89, 0xFF])
        #expect(PD01Command.latticeStart.bytes == [0x51, 0x78, 0xA6, 0, 0x0B, 0, 0xAA, 0x55, 0x17, 0x38, 0x44, 0x5F, 0x5F, 0x5F, 0x44, 0x38, 0x2C, 0xA1, 0xFF])
        #expect(PD01Command.latticeEnd.bytes == [0x51, 0x78, 0xA6, 0, 0x0B, 0, 0xAA, 0x55, 0x17, 0, 0, 0, 0, 0, 0, 0, 0x17, 0x11, 0xFF])
        #expect(PD01Command.speed(25).bytes == [0x51, 0x78, 0xBD, 0, 1, 0, 0x19, 0x4F, 0xFF])
        #expect(PD01Command.feed(48).bytes == [0x51, 0x78, 0xA1, 0, 2, 0, 0x30, 0, 0xF9, 0xFF])
    }

    @Test("Given a PD01 that answers, when I print, then it gets setup, every row, the feed and the end, in order")
    func sequence() async throws {
        #expect(try await run() == .completed)
        let ids = await printer.ids
        let rows = raster.bytes.count / 48
        #expect(ids == [0xA3, 0xA4, 0xAF, 0xBE, 0xA6] + Array(repeating: 0xA2, count: rows) + [0xBD, 0xA1, 0xA6, 0xA3])
        #expect(await printer.rows == raster.bytes)
    }

    @Test("Given a finished print, then it feeds enough to clear the tear edge")
    func feed() async throws {
        _ = try await run()
        #expect(await printer.frames.filter { $0.id == 0xA1 }.map(\.payload) == [[64, 0]])
    }

    @Test("Given it sends the other messages recorded while printing, then the job carries on as usual")
    func otherMessages() async throws {
        let inbox = NotificationInbox()
        for bytes: [UInt8] in [[0x51, 0x78, 0xD3, 1, 1, 0, 0x2D, 0xC3, 0xFF], [0x51, 0x78, 0xAE, 1, 1, 0, 0, 0, 0xFF]] {
            #expect(PrinterNotification.all(in: bytes).count == 1)
            inbox.handle(.notification(bytes))
        }
        #expect(inbox.flowFlags == 0)
        await printer.setEventHandler(inbox.handle)
        _ = try await printer.connect(to: nil, timeout: .seconds(1))
        #expect(try await PD01Job(raster: raster, intensity: 93, timings: .fast).run(on: printer, inbox: inbox) == .completed)
    }

    @Test("Given there's no paper, when I print, then nothing is sent and the app says it's out of paper")
    func noPaper() async {
        await printer.update { $0.hasNoPaper = true }
        await #expect(throws: PrintError.printer(.outOfPaper)) { try await run() }
        #expect(await printer.ids == [0xA3])
    }

    @Test("Given the paper runs out during a print, then the app says it's out of paper rather than printed")
    func runsOut() async {
        await printer.update { $0.runsOutOfPaper = true }
        await #expect(throws: PrintError.printer(.outOfPaper)) { try await run() }
    }

    @Test("Given the printer never answers, when I print, then nothing is printed and the app says it didn't reply")
    func silent() async {
        await printer.update { $0.answersState = false }
        await #expect(throws: PrintError.noPD01Reply) { try await run() }
        #expect(await printer.ids == [0xA3])
    }

    @Test("Given it doesn't answer at the end, then the job is unconfirmed rather than failed")
    func unconfirmed() async throws {
        await printer.update { $0.answersFinalState = false }
        #expect(try await run() == .completedWithoutConfirmation)
    }

    @Test("Rows are split to fit small writes")
    func smallWrites() async throws {
        await printer.update { $0.maximumWriteLength = 20 }
        _ = try await run()
        #expect(await printer.largestWrite <= 20)
        #expect(await printer.rows == raster.bytes)
    }

    @Test("Given the printer asks us to pause, then rows wait until it's ready and none are lost")
    func pauses() async throws {
        await printer.update { $0.flagAfterRow = (40, 0x10); $0.resumesAfter = .milliseconds(150) }
        #expect(try await run() == .completed)
        #expect(await printer.rowsWhilePaused == 0)
        #expect(await printer.rows == raster.bytes)
    }

    @Test("Given it stays paused and gave a reason, then that reason is shown; otherwise it is busy",
          arguments: [(UInt8(0x10), PrintError.printerBusy), (0x11, .printer(.outOfPaper)),
                      (0x14, .printer(.overheated)), (0x18, .printer(.lowBattery))])
    func staysPaused(flags: (UInt8, PrintError)) async {
        await printer.update { $0.flagAfterRow = (40, flags.0) }
        await #expect(throws: flags.1) { try await run() }
        #expect(await printer.rowCount == 40)
    }

    @Test("Given it disconnects mid-print, then the job fails as disconnected")
    func disconnects() async {
        await printer.update { $0.disconnectsAfterRow = 10 }
        await #expect(throws: PrintError.disconnected) { try await run() }
    }

    @Test("Darkness 1–100 sets the energy, staying well under the maximum until calibrated",
          arguments: [(UInt8(0), UInt16(245)), (1, 245), (50, 12250), (100, 24500), (255, 24500)])
    func darkness(value: (UInt8, UInt16)) async throws {
        _ = try await run(intensity: value.0)
        #expect(await printer.payload(0xAF) == [UInt8(value.1 & 0xFF), UInt8(value.1 >> 8)])
    }

    @Test("Several frames in one notification are all read, and damaged ones are ignored")
    func notifications() {
        let a3: [UInt8] = [0x51, 0x78, 0xA3, 1, 1, 0, 7, CRC8.checksum([7]), 0xFF]
        let ae: [UInt8] = [0x51, 0x78, 0xAE, 1, 1, 0, 0x10, 0x70, 0xFF]
        #expect(PrinterNotification.all(in: a3 + ae).map(\.id) == [0xA3, 0xAE])
        var damaged = ae
        damaged[7] = 0
        #expect(PrinterNotification.all(in: damaged).isEmpty)
        #expect(PrinterNotification.all(in: Array(ae.dropLast(2))).isEmpty)
    }

    @Test("Given it says it is still busy after the last row, then the job isn't finished until it stops being busy")
    func waitsWhileBusy() async throws {
        await printer.update { $0.busyReplies = 3 }
        #expect(try await run() == .completed)
        #expect(await Array(printer.ids.suffix(4)) == [0xA3, 0xA3, 0xA3, 0xA3])
    }

    @Test("Given it never stops being busy, then the job ends unconfirmed")
    func busyForever() async throws {
        await printer.update { $0.busyReplies = .max }
        #expect(try await run() == .completedWithoutConfirmation)
    }

    @Test("State replies recorded from a real PD01 say whether it is busy and whether it has paper", arguments: [
        ([0x51, 0x78, 0xA3, 0x01, 0x03, 0x00, 0x00, 0x00, 0xD7, 0x2B, 0xFF], false, false),
        ([0x51, 0x78, 0xA3, 0x01, 0x03, 0x00, 0x80, 0x01, 0x00, 0x1E, 0xFF], true, false),
        ([0x51, 0x78, 0xA3, 0x01, 0x03, 0x00, 0x00, 0x00, 0xFD, 0xFD, 0xFF], false, false),
        ([0x51, 0x78, 0xA3, 0x01, 0x03, 0x00, 0x80, 0x01, 0x1D, 0x4D, 0xFF], true, false),
        ([0x51, 0x78, 0xA3, 0x01, 0x03, 0x00, 0x00, 0x01, 0x01, 0x12, 0xFF], false, false),
        ([0x51, 0x78, 0xA3, 0x01, 0x03, 0x00, 0x80, 0x01, 0x0C, 0x3A, 0xFF], true, false),
        ([0x51, 0x78, 0xA3, 0x01, 0x03, 0x00, 0x01, 0x03, 0xE1, 0xFD, 0xFF], false, true),
        ([0x51, 0x78, 0xA3, 0x01, 0x03, 0x00, 0x11, 0x03, 0xE1, 0x5F, 0xFF], false, true),
    ] as [([UInt8], Bool, Bool)])
    func recorded(reply: (bytes: [UInt8], busy: Bool, noPaper: Bool)) throws {
        let note = try #require(PrinterNotification.all(in: reply.bytes).first)
        #expect(note.id == 0xA3)
        #expect(PD01.isBusy(note.payload) == reply.busy)
        #expect(PD01.hasNoPaper(note.payload) == reply.noPaper)
    }
}
