import Foundation
import Testing
@testable import MXW01Kit

@MainActor
@Suite("Saved printers")
struct PrinterBookTests {
    let suiteName = "test.\(UUID().uuidString)"
    var store: UserDefaults { UserDefaults(suiteName: suiteName)! }
    let kitchen = PrinterID("kitchen-id")
    let study = PrinterID("study-id")

    @Test("With nothing saved, there are no printers and none is active")
    func empty() {
        let book = PrinterBook(defaults: store)
        #expect(book.printers.isEmpty)
        #expect(book.active == nil)
    }

    @Test("Given I add a printer and name it, then it is saved and becomes active")
    func add() {
        let book = PrinterBook(defaults: store)
        book.add(study, name: "Study")
        book.add(kitchen, name: "  Kitchen ")
        #expect(book.printers.map(\.name) == ["Study", "Kitchen"])
        #expect(book.printers.allSatisfy { $0.model == .mxw01 })
        #expect(book.active?.name == "Kitchen")
    }

    @Test("Given no name is typed, then the printer is called MXW01, and the next one MXW01 2")
    func defaultNames() {
        let book = PrinterBook(defaults: store)
        book.add(study, name: "")
        #expect(book.suggestedName(for: .mxw01) == "MXW01 2")
        book.add(kitchen, name: "   ")
        #expect(book.printers.map(\.name) == ["MXW01", "MXW01 2"])
    }

    @Test("Adding a printer that is already saved renames it rather than listing it twice")
    func addTwice() {
        let book = PrinterBook(defaults: store)
        book.add(kitchen, name: "Kitchen")
        book.add(study, name: "Study")
        book.add(kitchen, name: "Dining room")
        #expect(book.printers.map(\.name) == ["Dining room", "Study"])
        #expect(book.active?.id == kitchen)
    }

    @Test("Given I choose a printer, when the app restarts, then it is still active")
    func survivesRestart() {
        let book = PrinterBook(defaults: store)
        book.add(kitchen, name: "Kitchen")
        book.add(study, name: "Study")
        book.activate(kitchen)
        let restarted = PrinterBook(defaults: store)
        #expect(restarted.active?.name == "Kitchen")
        #expect(restarted.printers == book.printers)
    }

    @Test("Given the share sheet switches printer, when the app comes back, then it follows")
    func sharedWithShareSheet() {
        let app = PrinterBook(defaults: store)
        app.add(kitchen, name: "Kitchen")
        app.add(study, name: "Study")
        let sheet = PrinterBook(defaults: store)
        sheet.activate(kitchen)
        app.reload()
        #expect(app.active?.id == kitchen)
    }

    @Test("A change made in one place never undoes a change made in the other")
    func changesMerge() {
        let app = PrinterBook(defaults: store)
        let sheet = PrinterBook(defaults: store)
        sheet.add(study, name: "Study")
        app.add(kitchen, name: "Kitchen")
        #expect(app.printers.map(\.name) == ["Study", "Kitchen"])
    }

    @Test("Renaming changes the name only; an empty name is ignored")
    func rename() {
        let book = PrinterBook(defaults: store)
        book.add(kitchen, name: "Kitchen")
        book.add(study, name: "Study")
        book.rename(kitchen, to: "Larder")
        book.rename(study, to: " ")
        #expect(book.printers.map(\.name) == ["Larder", "Study"])
        #expect(book.active?.id == study)
    }

    @Test("Given I remove the active printer, then another saved one becomes active")
    func removeActive() {
        let book = PrinterBook(defaults: store)
        book.add(kitchen, name: "Kitchen")
        book.add(study, name: "Study")
        book.remove(study)
        #expect(book.active?.id == kitchen)
        book.remove(kitchen)
        #expect(book.active == nil)
        #expect(PrinterBook(defaults: store).printers.isEmpty)
    }

    @Test("Removing a printer that isn't active leaves the active one alone")
    func removeOther() {
        let book = PrinterBook(defaults: store)
        book.add(kitchen, name: "Kitchen")
        book.add(study, name: "Study")
        book.remove(kitchen)
        #expect(book.active?.id == study)
    }

    @Test("Given an earlier version remembered a printer, when I upgrade, then it is the first saved printer, named MXW01")
    func upgrade() {
        store.set("old-id", forKey: "lastPrinterID")
        let book = PrinterBook(defaults: store)
        #expect(book.printers == [SavedPrinter(id: PrinterID("old-id"), name: "MXW01")])
        #expect(book.active?.id == PrinterID("old-id"))
    }

    @Test("Given the upgraded printer is removed, then it doesn't come back")
    func removedAfterUpgrade() {
        store.set("old-id", forKey: "lastPrinterID")
        PrinterBook(defaults: store).remove(PrinterID("old-id"))
        #expect(PrinterBook(defaults: store).printers.isEmpty)
    }
}
