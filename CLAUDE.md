# Lede

Minimalist, typography-first Markdown viewer/editor for macOS. See PLAN.md for decisions and FEATURES.md for the milestone checklist (tick items as they merge).

## Layout
- `project.yml`: XcodeGen spec, the source of truth for the Xcode project. `Lede.xcodeproj`, `App/Info.plist` and `App/Lede.entitlements` are generated and git-ignored.
- `App/Sources`: SwiftUI app target (document model, windows, toolbar).
- `QuickLook/Sources`: Quick Look preview extension (embedded in the app), built on PreviewKit's `StaticPreview`.
- `Packages/LedeKit`: all logic, as testable modules: MarkdownCore, MarkdownRender, Theming, EditorKit, PreviewKit.
- Themes: `Packages/LedeKit/Sources/Theming/Resources/Themes/*.mdtheme/theme.json`; preview CSS in `PreviewKit/Resources/base.css` uses only theme variables.

## Commands (macOS, Xcode 16+)
- Tests: `cd Packages/LedeKit && swift test`
- Project: `brew install xcodegen && xcodegen generate && open Lede.xcodeproj`
- CI build: `xcodebuild -project Lede.xcodeproj -scheme Lede -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build`
- Release zip (ad-hoc signed): `scripts/release.sh` → `build/release/Lede-<version>.zip`

## Conventions
- Swift 6 language mode, macOS 14+. Swift Testing for package tests.
- Keep UI-free logic in LedeKit; the app target stays thin.
- Preview loads nothing from the network; bundle all web assets.
- Design priority is reading comfort: follow the Design direction section of PLAN.md.
