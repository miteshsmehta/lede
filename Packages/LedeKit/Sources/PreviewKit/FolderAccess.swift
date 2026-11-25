import AppKit
import Foundation

/// Remembers which folders the user let Lede read (for images next to a document), using
/// app-scoped security bookmarks so access survives relaunches inside the sandbox.
@MainActor
public final class FolderAccess {
    public static let shared = FolderAccess()

    private let defaultsKey = "folderBookmarks"
    private var active: [String: URL] = [:]

    private init() {}

    /// The folder as an accessible URL if access was granted before, otherwise nil.
    public func accessibleDirectory(for directory: URL) -> URL? {
        let key = directory.standardizedFileURL.path
        if let url = active[key] { return url }
        guard let data = bookmarks[key] else { return nil }
        var stale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ), url.startAccessingSecurityScopedResource() else {
            return nil
        }
        if stale { save(url, for: key) }
        // The bookmark may be for a parent folder the user chose; its scope covers this folder, and
        // image paths must resolve against the document's own folder.
        active[key] = directory
        return directory
    }

    /// Asks the user to grant access to the folder. Returns the accessible URL, or nil if declined.
    public func requestAccess(to directory: URL) -> URL? {
        let panel = NSOpenPanel()
        panel.message = "Lede needs access to this folder to show the document's images."
        panel.prompt = "Allow Access"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = directory
        guard panel.runModal() == .OK, let chosen = panel.url else { return nil }
        let key = directory.standardizedFileURL.path
        // Access to a parent folder covers this one too.
        guard key == chosen.standardizedFileURL.path || key.hasPrefix(chosen.standardizedFileURL.path + "/") else {
            return nil
        }
        save(chosen, for: key)
        active[key] = directory
        return directory
    }

    private var bookmarks: [String: Data] {
        get { UserDefaults.standard.dictionary(forKey: defaultsKey) as? [String: Data] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: defaultsKey) }
    }

    private func save(_ url: URL, for key: String) {
        guard let data = try? url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil) else {
            return
        }
        bookmarks[key] = data
    }
}
