// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LedeKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MarkdownCore", targets: ["MarkdownCore"]),
        .library(name: "MarkdownRender", targets: ["MarkdownRender"]),
        .library(name: "Theming", targets: ["Theming"]),
        .library(name: "EditorKit", targets: ["EditorKit"]),
        .library(name: "PreviewKit", targets: ["PreviewKit"]),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-markdown.git", from: "0.7.0"),
    ],
    targets: [
        .target(
            name: "MarkdownCore",
            dependencies: [.product(name: "Markdown", package: "swift-markdown")]
        ),
        .target(
            name: "MarkdownRender",
            dependencies: ["MarkdownCore", .product(name: "Markdown", package: "swift-markdown")]
        ),
        .target(
            name: "Theming",
            resources: [.copy("Resources/Themes")]
        ),
        .target(
            name: "EditorKit",
            dependencies: ["MarkdownCore", "Theming", .product(name: "Markdown", package: "swift-markdown")]
        ),
        .target(
            name: "PreviewKit",
            dependencies: ["MarkdownCore"],
            resources: [.process("Resources"), .copy("Fonts"), .copy("Web")]
        ),
        .testTarget(name: "MarkdownCoreTests", dependencies: ["MarkdownCore"]),
        .testTarget(name: "MarkdownRenderTests", dependencies: ["MarkdownRender"]),
        .testTarget(name: "ThemingTests", dependencies: ["Theming"]),
        .testTarget(name: "EditorKitTests", dependencies: ["EditorKit", "MarkdownCore", "Theming"]),
        .testTarget(name: "PreviewKitTests", dependencies: ["PreviewKit"]),
    ]
)
