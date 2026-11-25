import Foundation
import WebKit

/// Serves local files to the preview, keeping it offline and sandbox-safe:
/// - `lede-asset://fonts/<file>` and `lede-asset://js/<file>`: bundled resources
/// - `lede-asset://doc/<relative path>`: files next to the open document (e.g. images),
///   only when the app has been granted access to that folder.
@MainActor
final class AssetSchemeHandler: NSObject, WKURLSchemeHandler {
    static let scheme = "lede-asset"

    /// Folder that `doc/` paths resolve against. Nil until access is granted.
    var documentDirectory: URL?

    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url,
              let fileURL = fileURL(for: url),
              let data = try? Data(contentsOf: fileURL) else {
            urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        let response = URLResponse(
            url: url,
            mimeType: Self.mimeType(forExtension: fileURL.pathExtension),
            expectedContentLength: data.count,
            textEncodingName: nil
        )
        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {}

    func fileURL(for url: URL) -> URL? {
        switch url.host {
        case "fonts": return Self.bundled(url, subdirectory: "Fonts")
        case "js": return Self.bundled(url, subdirectory: "Web")
        case "doc": return documentFile(for: url)
        default: return nil
        }
    }

    private func documentFile(for url: URL) -> URL? {
        guard let base = documentDirectory?.standardizedFileURL else { return nil }
        let relative = String(url.path.drop(while: { $0 == "/" }))
        guard !relative.isEmpty else { return nil }
        let candidate = base.appendingPathComponent(relative).standardizedFileURL
        // Never serve anything outside the granted folder.
        guard candidate.path.hasPrefix(base.path + "/") else { return nil }
        return candidate
    }

    nonisolated static func bundled(_ url: URL, subdirectory: String) -> URL? {
        let name = url.lastPathComponent as NSString
        return Bundle.module.url(
            forResource: name.deletingPathExtension,
            withExtension: name.pathExtension,
            subdirectory: subdirectory
        )
    }

    nonisolated static func mimeType(forExtension ext: String) -> String {
        switch ext.lowercased() {
        case "ttf": "font/ttf"
        case "otf": "font/otf"
        case "woff2": "font/woff2"
        case "js": "text/javascript"
        case "png": "image/png"
        case "jpg", "jpeg": "image/jpeg"
        case "gif": "image/gif"
        case "svg": "image/svg+xml"
        case "webp": "image/webp"
        case "heic": "image/heic"
        default: "application/octet-stream"
        }
    }
}
