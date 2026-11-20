import Foundation
import Testing

/// Checks the share extension's activation rule, read straight from its Info.plist, against the
/// kinds of things other apps share. iOS evaluates the same predicate to decide whether
/// Pocket Printer appears in the share sheet.
@Suite("When Pocket Printer appears in the share sheet")
struct ShareActivationTests {
    static let plistURL = URL(filePath: #filePath)
        .deletingLastPathComponent()  // MXW01KitTests
        .deletingLastPathComponent()  // Tests
        .deletingLastPathComponent()  // MXW01Kit
        .deletingLastPathComponent()  // Packages
        .deletingLastPathComponent()  // repository root
        .appending(path: "ShareExtension-Info.plist")

    static func rule() throws -> NSPredicate {
        let data = try Data(contentsOf: plistURL)
        let plist = try #require(
            try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        let attributes = try #require(
            (plist["NSExtension"] as? [String: Any])?["NSExtensionAttributes"] as? [String: Any])
        let format = try #require(attributes["NSExtensionActivationRule"] as? String,
                                  "The activation rule should be a predicate string")
        return NSPredicate(format: format)
    }

    /// What iOS passes to the predicate: one item per shared thing, each with typed attachments.
    static func shared(_ attachments: [[String]]) -> [String: Any] {
        ["extensionItems": [["attachments": attachments.map { ["registeredTypeIdentifiers": $0] }]]]
    }

    @Test("Given one image, then Pocket Printer is offered", arguments: [
        ["public.jpeg"], ["public.heic"], ["public.png"], ["public.heic", "com.apple.live-photo"],
    ])
    func oneImage(types: [String]) throws {
        #expect(try Self.rule().evaluate(with: Self.shared([types])))
    }

    @Test("Given one PDF, then Pocket Printer is offered")
    func onePDF() throws {
        #expect(try Self.rule().evaluate(with: Self.shared([["com.adobe.pdf"]])))
    }

    @Test("Given text, a link, or several images, then Pocket Printer is not offered", arguments: [
        [["public.plain-text"]],
        [["public.url"]],
        [["public.jpeg"], ["public.png"]],
        [["public.jpeg"], ["com.adobe.pdf"]],
        [],
    ])
    func notOffered(attachments: [[String]]) throws {
        #expect(try !Self.rule().evaluate(with: Self.shared(attachments)))
    }
}
