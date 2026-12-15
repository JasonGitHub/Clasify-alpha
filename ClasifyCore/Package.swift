// swift-tools-version: 6.0
import PackageDescription

// App state and reducer. Plain Swift: no UI or playback engine imports, so it builds and tests on Linux.
let package = Package(
    name: "ClasifyCore",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [.library(name: "ClasifyCore", targets: ["ClasifyCore"])],
    targets: [
        .target(name: "ClasifyCore", swiftSettings: [.unsafeFlags(["-O"])]),  // TEMPORARY probe: optimized core
        .testTarget(name: "ClasifyCoreTests", dependencies: ["ClasifyCore"]),
    ]
)
