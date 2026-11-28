import MarkdownRender
import Testing

@Suite struct HTMLRendererTests {
    let renderer = HTMLRenderer()

    @Test func rendersHeadingsAndEmphasis() {
        let html = renderer.render("# Hello\n\nSome *emphasis* and **strong** text.")
        #expect(html.contains("<h1 data-line=\"1\" data-end=\"2\">Hello</h1>"))
        #expect(html.contains("<em>emphasis</em>"))
        #expect(html.contains("<strong>strong</strong>"))
    }

    @Test func rendersGitHubTables() {
        let html = renderer.render("""
        | A | B |
        | - | - |
        | 1 | 2 |
        """)
        #expect(html.contains("<table data-line=\"1\""))
    }
}

@Suite struct SourceLineTests {
    let renderer = HTMLRenderer()

    @Test func tagsTopLevelBlocksWithLines() {
        let html = renderer.render("""
        # Title

        First paragraph
        still first.

        ---

        - one
        - two
        """)
        #expect(html.contains("<p data-line=\"3\" data-end=\"5\">"))
        #expect(html.contains("<hr data-line=\"6\" data-end=\"7\" />"))
        #expect(html.contains("<ul data-line=\"8\" data-end=\"10\">"))
        #expect(!html.contains("<li data-line"))
    }

    @Test func keepsLineNumbersAfterFootnoteDefinitions() {
        let html = renderer.render("""
        A[^1].

        [^1]: Note.

        # After
        """)
        #expect(html.contains("<h1 data-line=\"5\""))
    }

    @Test func leavesRawHTMLUntouched() {
        let html = renderer.render("<div class=\"x\">raw</div>\n")
        #expect(html.contains("<div class=\"x\">raw</div>"))
    }
}

@Suite struct FootnoteTests {
    let renderer = HTMLRenderer()

    @Test func rendersReferencesAndNotes() {
        let html = renderer.render("""
        Lede is fast[^speed] and calm[^1].

        [^speed]: Parses on a *background* thread.
        [^1]: Mostly.
        """)
        #expect(html.contains("<a href=\"#fn-1\" id=\"fnref-1\">1</a>"))
        #expect(html.contains("<a href=\"#fn-2\" id=\"fnref-2\">2</a>"))
        #expect(html.contains("<li id=\"fn-1\">Parses on a <em>background</em> thread."))
        #expect(!html.contains("[^speed]:"))
    }

    @Test func leavesCodeAlone() {
        let html = renderer.render("""
        Use `[^x]` literally[^x].

        ```
        [^x]: not a definition inside a fence
        ```

        [^x]: Real note.
        """)
        #expect(html.contains("<code>[^x]</code>"))
        #expect(html.contains("[^x]: not a definition inside a fence"))
        #expect(html.contains("<li id=\"fn-1\">Real note."))
    }

    @Test func noFootnotesMeansNoSection() {
        #expect(!renderer.render("Plain text.").contains("footnotes"))
    }
}

@Suite struct MathTests {
    let renderer = HTMLRenderer()

    @Test func rendersInlineMathUntouchedByMarkdown() {
        let html = renderer.render("Energy $E = mc^2$ and $a_1 * b_1$ here.")
        #expect(html.contains("<span class=\"math\" data-tex=\"E = mc^2\"></span>"))
        #expect(html.contains("data-tex=\"a_1 * b_1\""))
        #expect(!html.contains("<em>"))
    }

    @Test func leavesPricesAndEscapesAsText() {
        let html = renderer.render("It costs $5 and $10, or \\$3.")
        #expect(!html.contains("class=\"math"))
        #expect(html.contains("$5 and $10"))
    }

    @Test func rendersDisplayBlocksAndKeepsLines() {
        let html = renderer.render("""
        Intro.

        $$
        \\sum_{i=1}^n i = \\frac{n(n+1)}{2}
        $$

        # After
        """)
        #expect(html.contains("<span class=\"math display\" data-tex=\"\\sum_{i=1}^n i = \\frac{n(n+1)}{2}\"></span>"))
        #expect(html.contains("<h1 data-line=\"7\""))
    }

    @Test func ignoresDollarsInCode() {
        let html = renderer.render("""
        Use `$HOME` here.

        ```sh
        echo $PATH $x$
        ```
        """)
        #expect(!html.contains("class=\"math"))
        #expect(html.contains("<code>$HOME</code>"))
    }

    @Test func leavesUnclosedDisplayBlockAsWritten() {
        let html = renderer.render("$$\nx + y\n\nMore.")
        #expect(!html.contains("class=\"math"))
        #expect(html.contains("More."))
    }
}

@Suite struct FrontMatterRenderTests {
    @Test func rendersADetailsCard() {
        let html = HTMLRenderer().render("---\ntitle: Notes\ntags: [a, b]\n---\n\nBody.")
        #expect(html.hasPrefix("<header class=\"front-matter\" data-line=\"1\" data-end=\"5\">"))
        #expect(html.contains("<p class=\"fm-title\">Notes</p>"))
        #expect(html.contains("<span class=\"fm-tag\">a</span><span class=\"fm-tag\">b</span>"))
        #expect(!html.contains("<hr"))
        #expect(html.contains("<p data-line=\"6\""))
    }

    @Test func leavesTheCardOutWhenHidden() {
        let html = HTMLRenderer().render("---\ntitle: Notes\n---\n\nBody.", frontMatter: false)
        #expect(!html.contains("front-matter"))
        #expect(!html.contains("Notes"))
        #expect(html.hasPrefix("<p data-line=\"5\""))
    }
}
