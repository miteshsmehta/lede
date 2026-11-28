import Foundation
import Testing
@testable import PreviewKit

@Suite struct PreviewNavigationTests {
    @Test func loadsThePageItself() {
        #expect(PreviewNavigation.decide(url: URL(string: "about:blank"), userClicked: false) == .allow)
    }

    @Test func keepsInPageAnchors() throws {
        let anchor = try #require(URL(string: "about:blank#fn-1"))
        #expect(PreviewNavigation.decide(url: anchor, userClicked: true) == .allow, "parsed as \(anchor.absoluteString)")
        #expect(PreviewNavigation.decide(url: URL(string: "about:blank"), userClicked: true) == .cancel)
    }

    @Test func opensWebAndMailLinksExternally() {
        let web = URL(string: "https://example.com")!
        let mail = URL(string: "mailto:someone@example.com")!
        #expect(PreviewNavigation.decide(url: web, userClicked: true) == .openExternally(web))
        #expect(PreviewNavigation.decide(url: mail, userClicked: true) == .openExternally(mail))
    }

    @Test func ignoresScriptNavigationAndLocalSchemes() {
        #expect(PreviewNavigation.decide(url: URL(string: "https://example.com"), userClicked: false) == .cancel)
        #expect(PreviewNavigation.decide(url: URL(string: "file:///Applications/Calculator.app"), userClicked: true) == .cancel)
        #expect(PreviewNavigation.decide(url: URL(string: "x-apple-systempreferences:"), userClicked: true) == .cancel)
        #expect(PreviewNavigation.decide(url: nil, userClicked: true) == .cancel)
    }

    @Test func pageAllowsOnlyItsOwnScripts() {
        let page = PreviewTemplate.page(themeCSS: "", nonce: "n0nce")
        #expect(page.contains("script-src 'nonce-n0nce' lede-asset:;"))
        #expect(!page.contains("'unsafe-inline' lede-asset"))
        #expect(page.contains("<script nonce=\"n0nce\">"))
    }
}
