import Foundation
import Testing

@testable import RunaCore

@Suite struct OpenRequestTests {
    private func request(_ text: String) -> OpenRequest? { URL(string: text).flatMap(OpenRequest.init) }

    @Test func aFileURLOpensTheFile() {
        let file = URL(fileURLWithPath: "/tmp/specs/ux.md")
        #expect(OpenRequest(file) == OpenRequest(file: file))
    }

    @Test func theCommandNamesAFileAndALine() {
        #expect(
            request("runa://open?path=/tmp/specs/ux.md&line=120")
                == OpenRequest(file: URL(fileURLWithPath: "/tmp/specs/ux.md"), line: 120))
    }

    @Test func theCommandNamesAHeading() {
        #expect(
            request("runa://open?path=/tmp/a.md&heading=the-layout")
                == OpenRequest(file: URL(fileURLWithPath: "/tmp/a.md"), heading: "the-layout"))
    }

    /// The `runa` command encodes each byte of the path.
    @Test func eachByteOfThePathCanBeEncoded() {
        #expect(
            request("runa://open?path=%2F%74%6D%70%2F%61%20%26%20%C3%A4%2E%6D%64")?.file
                == URL(fileURLWithPath: "/tmp/a & ä.md"))
    }

    @Test func aLineThatIsNoPositiveNumberIsIgnored() {
        #expect(request("runa://open?path=/tmp/a.md&line=0")?.line == nil)
        #expect(request("runa://open?path=/tmp/a.md&line=x")?.line == nil)
    }

    @Test(arguments: [
        "runa://open", "runa://open?line=3", "runa://open?path=relative.md", "runa://order?path=/tmp/a.md",
        "https://example.com/a.md",
    ])
    func otherURLsGiveNothing(_ text: String) {
        #expect(request(text) == nil)
    }
}
