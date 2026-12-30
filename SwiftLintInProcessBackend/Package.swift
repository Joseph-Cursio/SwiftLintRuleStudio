// swift-tools-version: 6.2
import PackageDescription

// The in-process SwiftLint backend for the sandboxed (Mac App Store) app target.
// Kept as a SEPARATE package so SwiftLint's heavy transitive deps (swift-syntax,
// SourceKitten) stay entirely out of SwiftLintRuleStudioCore and the non-sandboxed
// Studio target — only the Explorer target links this.
let package = Package(
    name: "SwiftLintInProcessBackend",
    platforms: [.macOS(.v14)],
    products: [
        .library(
            name: "SwiftLintInProcessBackend",
            targets: ["SwiftLintInProcessBackend"]
        ),
    ],
    dependencies: [
        .package(path: "../SwiftLintRuleStudioCore"),
        // Already in the graph through SwiftLint; used to match `excluded` the way
        // SwiftLint does when retracing its file walk (see SymlinkLoopCheck).
        .package(url: "https://github.com/ileitch/swift-filename-matcher", .upToNextMinor(from: "2.0.1")),
        // Pinned to the exact revision the sandbox spike proved viable on
        // Xcode 26.6 / Swift 6.3. This is the "hard-wired version" the App Store
        // edition ships; bump it (and re-verify) on a deliberate SwiftLint update.
        //
        // A fork carrying three commits on realm/SwiftLint e4d82f13, which the in-process
        // lint needs. One makes `Configuration.resetCache()` public and has it clear both
        // of SwiftLint's configuration caches (see SwiftLintInProcessActor.lint). One adds
        // `ConfigurationFileContents`, so that SwiftLint loads the text of the configs that
        // was checked (see InProcessConfiguration.root). The last stops a crash on two
        // configs that name each other. Tag `rulestudio-config-hash-1`. On a bump,
        // cherry-pick them onto the new revision and tag it; go back to realm/SwiftLint
        // once it has equivalents.
        .package(
            url: "https://github.com/Joseph-Cursio/SwiftLint.git",
            revision: "977a5fc26f819b054007153feadfac050059bf0d"
        ),
    ],
    targets: [
        .target(
            name: "SwiftLintInProcessBackend",
            dependencies: [
                // Only the seam, not all of Core: this target implements the protocol and
                // wants none of the app's MainActor isolation default.
                .product(name: "SwiftLintCLISeam", package: "SwiftLintRuleStudioCore"),
                .product(name: "SwiftLintFramework", package: "SwiftLint"),
                .product(name: "FilenameMatcher", package: "swift-filename-matcher"),
            ],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "SwiftLintInProcessBackendTests",
            dependencies: [
                "SwiftLintInProcessBackend",
                .product(name: "SwiftLintCLISeam", package: "SwiftLintRuleStudioCore"),
                .product(name: "SwiftLintRuleStudioCore", package: "SwiftLintRuleStudioCore"),
                .product(name: "SwiftLintRuleStudioCoreTestSupport", package: "SwiftLintRuleStudioCore"),
                // The rule-list agreement tests read SwiftLint's own resolved configuration.
                .product(name: "SwiftLintFramework", package: "SwiftLint"),
            ],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
