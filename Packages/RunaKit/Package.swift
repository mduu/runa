// swift-tools-version: 6.2
import PackageDescription

/// Shared kernel + one target per feature slice (see specs/architecture.md §3).
/// Feature slices depend only on the shared kernel, never on each other.
let sharedKernel: [Target.Dependency] = ["RunaCore", "Platform", "DesignSystem"]

let featureSlices = [
    "FeatureLibrary",
    "FeatureEditor",
    "FeatureDiagrams",
    "FeatureSearch",
    "FeatureGit",
    "FeatureWorktrees",
    "FeatureClaude",
    "FeatureTerminal",
    "FeatureUpdates",
]

let allModules = ["RunaCore", "Platform", "DesignSystem"] + featureSlices

/// Third-party dependencies per slice (keep minimal, see AGENTS.md).
/// - MarkdownEngine (Apache 2.0): the live preview editor, used only in `FeatureEditor/Adapters`. A patched copy,
///   see Packages/swift-markdown-engine/RUNA-PATCHES.md.
/// - SwiftTerm (MIT): terminal emulator and PTY for the terminal panel.
let sliceDependencies: [String: [Target.Dependency]] = [
    "FeatureEditor": [
        .product(name: "MarkdownEngine", package: "swift-markdown-engine"),
        .product(name: "MarkdownEngineCodeBlocks", package: "swift-markdown-engine"),
    ],
    "FeatureTerminal": [.product(name: "SwiftTerm", package: "SwiftTerm")],
]

/// Resources per slice. FeatureDiagrams: the pinned Mermaid bundle (MIT) and its page.
let sliceResources: [String: [Resource]] = [
    "FeatureDiagrams": [.copy("Resources/mermaid")]
]

let package = Package(
    name: "RunaKit",
    defaultLocalization: "en",
    platforms: [.macOS("27.0")],
    products: [
        .library(name: "RunaKit", targets: allModules)
    ],
    dependencies: [
        .package(path: "../swift-markdown-engine"),
        .package(url: "https://github.com/migueldeicaza/SwiftTerm", exact: "1.99.4"),
    ],
    targets: [
        .target(name: "RunaCore"),
        .target(name: "Platform", dependencies: ["RunaCore"]),
        .target(name: "DesignSystem", dependencies: ["RunaCore"]),
    ]
        + featureSlices.map {
            .target(
                name: $0, dependencies: sharedKernel + (sliceDependencies[$0] ?? []),
                resources: sliceResources[$0])
        }
        + allModules.map { .testTarget(name: "\($0)Tests", dependencies: [.target(name: $0)]) }
)
