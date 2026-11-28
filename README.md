<p align="center">
  <img src="design/icon/lede-icon-1024.png" width="128" alt="Lede app icon">
</p>

<h1 align="center">Lede</h1>

<p align="center">A calm, typography-first Markdown viewer and editor for macOS.</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14%2B-14152B?logo=apple&logoColor=white" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-6-5B3FD9?logo=swift&logoColor=white" alt="Swift 6">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-4F5466" alt="MIT license"></a>
  <a href="../../releases/latest"><img src="https://img.shields.io/github/v/release/miteshsmehta/lede?color=5B3FD9&label=release" alt="Latest release"></a>
</p>

<p align="center">
  <img src="docs/screenshots/window.png" alt="Lede on macOS: the editor and preview side by side, with the contents panel">
</p>

Lede opens your Markdown files in a readable preview, with an editor alongside when you want to write.

## Features

- **Reading first:** three typeface pairings (Paper, Folio, Ledger), Light, Sepia and Dark appearances, adjustable text size, and readable, wide or full-width layouts.
- **Side by side:** a plain-text editor with Markdown highlighting and a live preview, with synced scrolling. Show the editor, the preview, or both.
- **Contents panel:** the document's outline with reading time, highlighting the section you're in.
- **Rich Markdown:** GitHub-flavoured Markdown, footnotes, task lists, syntax-highlighted code, KaTeX math, and Mermaid diagrams in one calm style.
- **Diagrams for presenting:** expand any diagram to fill the window, then zoom and pan.
- **Front matter:** YAML front matter shows as a small card with title, date, author and tags. You can hide it.
- **Writing helpers:** shortcuts for bold, italic, links, headings and lists, list continuation, table formatting, and find and replace.
- **Export:** print, PDF and self-contained HTML that match what you see.
- **Quick Look:** press Space on a `.md` file in Finder to preview it.
- **Private by design:** sandboxed, and the preview never loads anything from the network. Fonts, math and diagram libraries are bundled.

<p align="center">
  <img src="docs/screenshots/dark.png" width="49%" alt="Dark appearance">
  <img src="docs/screenshots/sepia.png" width="49%" alt="Sepia appearance">
</p>

<p align="center">
  <img src="docs/screenshots/diagram.png" alt="A Mermaid diagram expanded in the zoomable viewer">
</p>

## Install

Requires macOS 14 Sonoma or later.

1. Download `Lede-<version>.zip` from [Releases](../../releases) and unzip it.
2. Move **Lede** to your Applications folder.
3. Lede isn't notarized yet, so macOS blocks the first launch. Open Lede once, then go to **System Settings › Privacy & Security**, click **Open Anyway** next to the message about Lede, and confirm. Or run:

   ```sh
   xattr -dr com.apple.quarantine /Applications/Lede.app
   ```

## Build from source

Requires Xcode 16 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
xcodegen generate
open Lede.xcodeproj
```

- Run the tests: `cd Packages/LedeKit && swift test`
- Build a release zip (signed ad hoc): `scripts/release.sh`, which writes `build/release/Lede-<version>.zip`

### Project layout

| Path | What's there |
| --- | --- |
| `project.yml` | XcodeGen spec, the source of truth for the Xcode project |
| `App/` | The SwiftUI app: document windows, toolbar, menus, contents panel |
| `QuickLook/` | The Quick Look preview extension |
| `Packages/LedeKit/` | All the logic, as tested modules: MarkdownCore, MarkdownRender, Theming, EditorKit, PreviewKit |
| `Samples/` | Example documents |

## Acknowledgements

Lede is built on [swift-markdown](https://github.com/swiftlang/swift-markdown), [highlight.js](https://highlightjs.org), [KaTeX](https://katex.org) and [Mermaid](https://mermaid.js.org), with the typefaces Alegreya, JetBrains Mono, Literata, Manrope, Outfit, Plus Jakarta Sans and Source Serif 4. Their licences are in `Packages/LedeKit/Sources/PreviewKit/Fonts/Licenses` and `Web/Licenses`.

## Contributing

Issues and ideas are welcome: see [CONTRIBUTING.md](CONTRIBUTING.md). To report a security problem, see [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE)
