// swift-tools-version: 5.9
import PackageDescription

// A reduced copy of swift-markdown-engine 0.16.0 with Runa's patches. See RUNA-PATCHES.md.
let package = Package(
    name: "swift-markdown-engine",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MarkdownEngine", targets: ["MarkdownEngine"]),
        .library(name: "MarkdownEngineCodeBlocks", targets: ["MarkdownEngineCodeBlocks"]),
    ],
    targets: [
        .target(name: "MarkdownEngine"),
        .target(
            name: "MarkdownEngineCodeBlocks", dependencies: ["MarkdownEngine"],
            resources: [.copy("Resources/highlight.min.js"), .copy("Resources/highlight.js-LICENSE.txt")]),
    ]
)
