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

@Suite struct LineIndexTests {
    @Test func mapsOffsetsAndLines() {
        let index = LineIndex("ab\ncd\n\nef")
        #expect(index.lineCount == 4)
        #expect(index.offset(ofLine: 1) == 0)
        #expect(index.offset(ofLine: 2) == 3)
        #expect(index.offset(ofLine: 4) == 7)
        #expect(index.offset(ofLine: 99) == 7)
        #expect(index.line(atOffset: 0) == 1)
        #expect(index.line(atOffset: 4) == 2)
        #expect(index.line(atOffset: 6) == 3)
        #expect(index.line(atOffset: 8) == 4)
    }
}

@Suite struct ScrollSyncTests {
    @MainActor @Test func forwardsScrollsOnlyWhenEnabled() {
        let sync = ScrollSync()
        var previewLines: [Double] = []
        sync.scrollPreview = { line, _ in previewLines.append(line) }
        sync.editorDidScroll(to: 12.5)
        sync.isEnabled = false
        sync.editorDidScroll(to: 20)
        #expect(previewLines == [12.5])
        #expect(sync.currentLine == 20)
        sync.jump(to: 3)
        #expect(previewLines == [12.5, 3])
        sync.isEnabled = true
        sync.previewDidScroll(to: 40, reading: 52, atEnd: false)
        #expect(sync.currentLine == 52)
        sync.previewDidScroll(to: 41, reading: 53, atEnd: true)
        #expect(sync.currentLine == Int.max)
    }
}
