// swift-tools-version: 6.0
import PackageDescription

// The MIPLIB panel runner (§11.2): a package of its own that depends on the solver by path,
// so it compiles the main sources as they are in the working tree. Swift 5 mode: it is a
// measuring tool, not part of the solver's concurrency contract.
let package = Package(
    name: "MIPLIBRunner",
    platforms: [.macOS(.v12)],
    dependencies: [
        .package(path: "../.."),
    ],
    targets: [
        .executableTarget(
            name: "Runner",
            dependencies: [.product(name: "ZTronLPOptimizer", package: "ZTronLPOptimizer")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
