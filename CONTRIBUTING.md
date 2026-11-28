# Contributing

Thanks for your interest in Lede.

- **Bugs and ideas:** open an [issue](../../issues/new/choose). For a rendering bug, a short Markdown file that shows it helps a lot.
- **Pull requests:** Lede is maintained by one person, and pull requests are limited to collaborators for now. If you'd like to contribute code, open an issue first to talk it through.

## Development

Requires macOS 14+, Xcode 16+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
xcodegen generate
open Lede.xcodeproj
cd Packages/LedeKit && swift test
```

Keep logic in `Packages/LedeKit`, with tests, and keep the app target thin. The preview must never load anything from the network: bundle any new web asset, along with its licence file.
