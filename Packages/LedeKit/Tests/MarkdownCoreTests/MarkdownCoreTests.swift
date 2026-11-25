import MarkdownCore
import Testing

@Suite struct OutlineTests {
    @Test func collectsHeadingsInOrder() {
        let document = MarkdownParser().parse("""
        # Title

        Intro.

        ## Section one

        ### Detail
        """)
        let items = Outline.items(in: document)
        #expect(items.map(\.title) == ["Title", "Section one", "Detail"])
        #expect(items.map(\.level) == [1, 2, 3])
        #expect(items.first?.line == 1)
    }
}

@Suite struct TextStatsTests {
    @Test func countsWords() {
        #expect(TextStats("Hello  brave\nnew world").words == 4)
        #expect(TextStats("").readingMinutes == 0)
        #expect(TextStats("one").readingMinutes == 1)
    }
}

@Suite struct LocalImagesTests {
    @Test func detectsRelativeImages() {
        #expect(LocalImages.present(in: "![a](./img.png)"))
        #expect(LocalImages.present(in: "![a](images/b.jpg)"))
        #expect(!LocalImages.present(in: "![a](https://example.com/a.png)"))
        #expect(!LocalImages.present(in: "No images here."))
    }

    @Test func classifiesSources() {
        #expect(LocalImages.isRelative("a/b:c.png"))
        #expect(!LocalImages.isRelative("data:image/png;base64,xx"))
        #expect(!LocalImages.isRelative("/abs/path.png"))
    }
}
