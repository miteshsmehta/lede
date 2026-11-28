import AppKit
import WebKit

/// What the preview does with a navigation: the page itself is loaded once and never navigates away.
enum PreviewNavigation: Equatable {
    /// Stay in the page (its initial load, or an in-page anchor such as a footnote).
    case allow
    /// Hand a clicked web or mail link to the user's browser or mail app.
    case openExternally(URL)
    /// Ignore it: script-driven navigation, or a link to a local file or app scheme.
    case cancel

    /// Schemes a clicked link may open outside Lede.
    static let externalSchemes: Set<String> = ["http", "https", "mailto"]

    static func decide(url: URL?, userClicked: Bool) -> PreviewNavigation {
        guard let url, let scheme = url.scheme?.lowercased() else { return .cancel }
        if scheme == "about" {
            // about:blank is the page itself; a clicked about:blank#id is an in-page anchor. Foundation
            // versions differ on how they split (or escape) the fragment of an about: URL, so only a
            // click on the bare page URL is ignored. An about: URL can't reach files or apps.
            return userClicked && url.absoluteString.lowercased() == "about:blank" ? .cancel : .allow
        }
        if userClicked, externalSchemes.contains(scheme) { return .openExternally(url) }
        return .cancel
    }

    @MainActor
    static func policy(for action: WKNavigationAction) -> WKNavigationActionPolicy {
        switch decide(url: action.request.url, userClicked: action.navigationType == .linkActivated) {
        case .allow:
            return .allow
        case .openExternally(let url):
            NSWorkspace.shared.open(url)
            return .cancel
        case .cancel:
            return .cancel
        }
    }
}
