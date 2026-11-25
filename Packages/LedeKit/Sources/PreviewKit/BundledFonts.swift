import CoreText
import Foundation

/// Registers Lede's bundled fonts with the app process so AppKit views (the editor) can use them too.
public enum BundledFonts {
    public static func register() {
        guard let urls = Bundle.module.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") else { return }
        CTFontManagerRegisterFontURLs(urls as CFArray, .process, true, nil)
    }
}
