import Foundation
import Testing
@testable import Theming

@Suite struct ThemeTests {
    @Test(arguments: Theme.builtIn)
    func bundledThemeFileMatchesBuiltIn(_ builtIn: Theme) throws {
        let url = try #require(ThemeLoader.bundledThemeURL(named: builtIn.name))
        let theme = try ThemeLoader.load(from: url)
        #expect(theme == builtIn)
    }

    @Test func cssExposesVariablesForBothAppearances() {
        let css = Theme.paper.css()
        #expect(css.contains("--accent: #5B3FD9;"))
        #expect(css.contains("prefers-color-scheme: dark"))
        #expect(css.contains("--accent: #9B8CFF;"))
    }
}

@Suite struct SepiaTests {
    @Test func swapsOnlyTheLightPalette() {
        let sepia = Theme.paper.onSepia()
        #expect(sepia.id != Theme.paper.id)
        #expect(sepia.fonts == Theme.paper.fonts)
        #expect(sepia.dark == Theme.paper.dark)
        #expect(sepia.css().contains("--bg: #F5EEDF"))
    }
}
