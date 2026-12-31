import Foundation

/// The open-source projects the printer protocols come from, with the notices their MIT licences ask to be included.
public struct Acknowledgement: Sendable, Identifiable {
    public let project: String
    public let authors: String
    public let url: URL
    public let usedFor: String
    public let copyright: String
    public let licence = "MIT License"

    public var id: String { project }

    /// The licence text, as in the project's LICENSE file, with its line breaks joined into paragraphs.
    public var notice: String {
        "\(licence)\n\n\(copyright)\n\n\(Self.mitPermission)\n\n\(Self.mitWarranty)"
    }

    public static let all: [Acknowledgement] = [
        Acknowledgement(
            project: "MXW01-catprinter",
            authors: "dave9123 and jeremy46231, from rbaron's catprinter",
            url: URL(string: "https://github.com/dave9123/MXW01-catprinter")!,
            usedFor: "The MXW01 printer protocol",
            copyright: "Copyright (c) 2021 rbaron"),
        Acknowledgement(
            project: "pd01printer",
            authors: "yeicor",
            url: URL(string: "https://github.com/yeicor/pd01printer")!,
            usedFor: "The PD01 printer protocol",
            copyright: "Copyright (c) 2024 PD01 Label Printer Contributors"),
        Acknowledgement(
            project: "meowprint",
            authors: "velikodniy",
            url: URL(string: "https://github.com/velikodniy/meowprint")!,
            usedFor: "Notes on PD01 printers and their variants",
            copyright: "Copyright (c) 2026 Vadim Velicodnii"),
    ]

    static let mitPermission = """
        Permission is hereby granted, free of charge, to any person obtaining a copy of this software and \
        associated documentation files (the "Software"), to deal in the Software without restriction, including \
        without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell \
        copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the \
        following conditions:

        The above copyright notice and this permission notice shall be included in all copies or substantial \
        portions of the Software.
        """

    static let mitWarranty = """
        THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT \
        LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO \
        EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER \
        IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE \
        USE OR OTHER DEALINGS IN THE SOFTWARE.
        """
}
