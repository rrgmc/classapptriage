import Foundation
import Testing

@testable import TriageKit

@Suite struct MessageBodyTests {
    /// The parts as text, with a picture as `[address]`.
    private func parts(_ source: String) -> [String] {
        MessageBody(parsing: source).parts.map {
            switch $0 {
            case .text(let text): String(text.characters)
            case .picture(let picture): "[\(picture.url.absoluteString)]"
            }
        }
    }

    private func text(_ source: String) -> AttributedString {
        guard case .text(let text) = MessageBody(parsing: source).parts.first else { return "" }
        return text
    }

    // MARK: - Spaces

    @Test func aSpaceNextToALinkIsNotAPartOfIt() {
        let sources = [
            "a <a href=\"https://example.com/\">b</a> <u>c</u>", "a <a href=\"https://example.com/\">b </a><u>c</u>",
        ]
        for source in sources {
            let text = text(source)
            #expect(String(text.characters) == "a b c")
            let linked = text.runs.filter { $0.link != nil }.map { String(text[$0.range].characters) }
            #expect(linked == ["b"])
        }
    }

    // MARK: - Pictures

    @Test func picturesKeepTheirPlaceInTheText() {
        let source = """
            <p>Hello</p><p><img src="https://example.com/flyer.png" alt=" The flyer "></p><p>Bye\
            <a href="https://example.com/"><img src='//example.com/logo.png'/></a></p>
            """
        #expect(parts(source) == ["Hello", "[https://example.com/flyer.png]", "Bye", "[https://example.com/logo.png]"])
        let body = MessageBody(parsing: source)
        #expect(
            body.parts[1]
                == .picture(
                    BodyPicture(url: URL(string: "https://example.com/flyer.png")!, description: "The flyer")))
        #expect(
            body.parts[3]
                == .picture(
                    BodyPicture(
                        url: URL(string: "https://example.com/logo.png")!, link: URL(string: "https://example.com/"))))
        #expect(!body.hasUnknownObjects)
    }

    @Test func aBodyCanBeOnlyAPicture() {
        #expect(parts("<img src=\"data:image/png;base64,AAAA\">") == ["[data:image/png;base64,AAAA]"])
    }

    @Test func pictureAddresses() {
        func address(_ source: String?) -> String? { MessageBody.pictureURL(source)?.absoluteString }
        #expect(address(" https://example.com/a.png ") == "https://example.com/a.png")
        #expect(address("http://example.com/a.png") == "https://example.com/a.png")
        #expect(address("//example.com/a.png") == "https://example.com/a.png")
        #expect(address("https://example.com/a b.png") == "https://example.com/a%20b.png")
        #expect(address("data:image/png;base64,AAAA") == "data:image/png;base64,AAAA")
        #expect(address("data:text/html,x") == nil)
        #expect(address("file:///etc/a.png") == nil)
        #expect(address("cid:1") == nil)
        #expect(address(nil) == nil)
    }

    @Test func whatCannotBeShownIsReportedAndLeftOut() {
        let body = MessageBody(parsing: "<p>Pay <iframe src='x'>No frames</iframe><b>now</b>\u{FFFC}</p>")
        #expect(body.hasUnknownObjects)
        #expect(parts("<p>Pay <iframe src='x'>No frames</iframe><b>now</b>\u{FFFC}</p>") == ["Pay now"])
        #expect(MessageBody(parsing: "<p>a<img src='cid:1'></p>").hasUnknownObjects)
        #expect(!MessageBody(parsing: "<p>a</p>").hasUnknownObjects)
        // Without an end tag, the rest of the message is still shown.
        #expect(parts("<p>a<video src='x'></p><p>b</p>") == ["a\n\nb"])
    }

    // MARK: - Text

    @Test func paragraphsBreaksAndSpaces() {
        #expect(parts("<p>One\n   two</p>\n<p>three<br>four</p>") == ["One two\n\nthree\nfour"])
        #expect(parts("<div>a</div><div>b</div>") == ["a\nb"])
        #expect(parts("<p>a</p><p><br></p><p>&nbsp;</p><p>b</p>") == ["a\n\n\u{A0}\n\nb"])
        #expect(parts("a<br><br><br><br>b") == ["a\n\nb"])
        #expect(parts("<p>a</p> <p> b <i> c</i></p>") == ["a\n\nb c"])
        #expect(parts("<pre>a\n  b</pre>") == ["<pre>a\n  b</pre>"])
        #expect(parts("<p></p><pre>a\n  b</pre>") == ["a\n  b"])
    }

    @Test func listsHaveMarkersAndIndents() {
        #expect(parts("<p>x</p><ul><li>a</li><li><p>b</p></li></ul><p>y</p>") == ["x\n\n•\ta\n•\tb\n\ny"])
        #expect(parts("<ol><li>a<ul><li>b</ul><li>c</ol>") == ["1.\ta\n•\tb\n2.\tc"])
        let indents = text("<ol><li>a<ul><li>b</ul><li>c</ol>").runs.compactMap { $0[BodyAttributes.Indent.self] }
        #expect(Set(indents) == [1, 2])
    }

    @Test func styles() {
        let styled = text(
            "<h2>T</h2><p><b>b</b><em>i</em><span style='font-weight: 700; text-decoration: underline'>s</span></p>")
        let runs = styled.runs.map { (String(styled[$0.range].characters), $0) }
        func run(_ text: String) -> AttributedString.Runs.Run? { runs.first { $0.0 == text }?.1 }
        #expect(run("T")?[BodyAttributes.HeadingLevel.self] == 2)
        #expect(run("b")?.inlinePresentationIntent == .stronglyEmphasized)
        #expect(run("i")?.inlinePresentationIntent == .emphasized)
        #expect(run("s")?.inlinePresentationIntent == .stronglyEmphasized)
        #expect(run("s")?[BodyAttributes.Underlined.self] == true)
    }

    @Test func linksAreKeptWhenTheyAreSafe() {
        func link(_ source: String) -> String? { text(source).runs.compactMap(\.link).first?.absoluteString }
        #expect(link("<a href='https://example.com/a?b=1&amp;c=2'>x</a>") == "https://example.com/a?b=1&c=2")
        #expect(link("<a href='www.example.com'>x</a>") == "https://www.example.com")
        #expect(link("<a href='mailto:a@example.com'>x</a>") == "mailto:a@example.com")
        #expect(link("<a href='tel:+15555550100'>x</a>") == "tel:+15555550100")
        #expect(link("<a href='javascript:alert(1)'>x</a>") == nil)
        #expect(link("<a href='file:///etc/passwd'>x</a>") == nil)
    }

    @Test func plainAddressesBecomeLinks() {
        let found = text("Veja https://example.com/a e escreva para a@example.com.")
        #expect(
            found.runs.compactMap(\.link).map(\.absoluteString) == ["https://example.com/a", "mailto:a@example.com"])
        // A link whose text is another address keeps its own target.
        let own = text("<a href='https://example.com/real'>https://example.com/shown</a>")
        #expect(own.runs.compactMap(\.link).map(\.absoluteString) == ["https://example.com/real"])
    }

    @Test func plainText() {
        #expect(parts("1 < 2, <imagine>\r\nnext &amp; last ") == ["1 < 2, <imagine>\nnext &amp; last"])
        #expect(MessageBody(parsing: " \n\u{A0}").isEmpty)
        #expect(MessageBody(parsing: "<p> </p>").isEmpty)
    }

    @Test func characterReferences() {
        #expect(parts("<p>Informa&ccedil;&atilde;o &#8211; &#x1F600; &lt;b&gt; &unknown; R&D</p>") == [
            "Informação – 😀 <b> &unknown; R&D"
        ])
        #expect(HTMLEntities.decode("&Agrave;&yuml;&nbsp;&szlig;&times;&divide;") == "Àÿ\u{A0}ß×÷")
        #expect(HTMLEntities.decode("&#0;&#xD800;") == "\u{FFFD}\u{FFFD}")
    }

    @Test func mistakesAreForgiven() {
        #expect(parts("<p>a <b>b</p><p>c</b> d") == ["a b\n\nc d"])
        #expect(parts("<p>a<!-- <b>x</b> --> b<style>p { color: red }</style><script>x</script></p>") == ["a b"])
        #expect(parts("<p>1 < 2 and <") == ["1 < 2 and <"])
        #expect(parts("<p title=\"a > b\">x</p") == ["x"])
        #expect(parts("<p>x<") == ["x<"])
        #expect(parts("<img") == ["<img"] || parts("<img").isEmpty)
    }

    @Test func tables() {
        #expect(parts("<p></p><table><tr><td>a</td><td>b</td></tr><tr><td>c<td>d</table>") == ["a\tb\nc\td"])
    }
}
