import Testing
@testable import MXW01Kit

@Suite("Acknowledgements")
struct AcknowledgementsTests {
    @Test("Given the app, when I open Acknowledgements, then it credits each project the printer protocols come from, MXW01 first")
    func creditsEachProject() {
        #expect(Acknowledgement.all.map(\.project) == [
            "MXW01-catprinter", "pd01printer", "meowprint",
        ])
    }

    @Test("Given each credited project, then its notice is the MIT License with that project's own copyright line")
    func eachNoticeIsMIT() {
        let copyrights = [
            "Copyright (c) 2021 rbaron",
            "Copyright (c) 2024 PD01 Label Printer Contributors",
            "Copyright (c) 2026 Vadim Velicodnii",
        ]
        #expect(Acknowledgement.all.map(\.copyright) == copyrights)
        for credit in Acknowledgement.all {
            #expect(credit.licence == "MIT License")
            #expect(credit.notice.hasPrefix("MIT License\n\n\(credit.copyright)\n\n"))
            #expect(credit.notice.contains(
                "The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software."))
            #expect(credit.notice.hasSuffix(
                "ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE."))
        }
    }

    @Test("Given each credited project, then it links to its source and says what Pocket Printer uses it for")
    func eachLinksAndExplains() {
        #expect(Acknowledgement.all.map(\.url.absoluteString) == [
            "https://github.com/dave9123/MXW01-catprinter",
            "https://github.com/yeicor/pd01printer",
            "https://github.com/velikodniy/meowprint",
        ])
        for credit in Acknowledgement.all {
            #expect(!credit.usedFor.isEmpty)
        }
    }
}
