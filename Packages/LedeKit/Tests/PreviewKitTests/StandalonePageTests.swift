import Foundation
@testable import PreviewKit
import Testing

@Suite struct StandalonePageTests {
    @Test func dropsDarkModeBlocks() {
        let css = ":root { --bg: #fff; }\n@media (prefers-color-scheme: dark) { :root { --bg: #000; } .x { a: b; } }\np { color: red; }"
        let result = StandalonePage.removeDarkMode(from: css)
        #expect(!result.contains("#000"))
        #expect(result.contains("--bg: #fff"))
        #expect(result.contains("p { color: red; }"))
    }

    @Test func pinsDarkModeForDarkExports() {
        let css = "@media (prefers-color-scheme: dark) { :root { --bg: #000; } }"
        let result = StandalonePage.finish(css, keepingFamilies: [], dark: true) { _ in nil }
        #expect(result.contains("@media all { :root { --bg: #000; } }"))
    }

    @Test func parsesComputedColors() {
        let color = DocumentExporter.color(css: "rgb(20, 22, 31)")
        #expect(color != nil)
        #expect(abs((color?.redComponent ?? 0) - 20.0 / 255) < 0.001)
        #expect(DocumentExporter.color(css: "transparent") == nil)
    }

    @Test func keepsAndEmbedsOnlyUsedFonts() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let font = folder.appendingPathComponent("Used.ttf")
        try Data([1, 2, 3]).write(to: font)
        let html = """
        <style>@font-face { font-family: "Used"; src: url("lede-asset://fonts/Used.ttf") format("truetype"); }
        @font-face { font-family: "Unused"; src: url("lede-asset://fonts/Unused.ttf") format("truetype"); }</style>
        """
        let result = StandalonePage.finish(html, keepingFamilies: ["Used"]) { url in
            url.lastPathComponent == "Used.ttf" ? font : nil
        }
        #expect(result.contains("url(\"data:font/ttf;base64,AQID\")"))
        #expect(!result.contains("Unused"))
    }

    @Test func embedsLocalImages() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let image = folder.appendingPathComponent("a.png")
        try Data([9]).write(to: image)
        let result = StandalonePage.finish(
            "<img src=\"lede-asset://doc/a.png\"><img src=\"lede-asset://doc/missing.png\">",
            keepingFamilies: []
        ) { url in url.lastPathComponent == "a.png" ? image : nil }
        #expect(result.contains("src=\"data:image/png;base64,CQ==\""))
        #expect(result.contains("src=\"lede-asset://doc/missing.png\""))
    }
}
