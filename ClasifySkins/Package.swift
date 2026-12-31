// swift-tools-version: 6.0
import PackageDescription

// The skins: SwiftUI views that render AppState and send input actions. They hold no logic.
// A package of its own, so `swift test` runs their snapshot tests on macOS without the app.
let package = Package(
    name: "ClasifySkins",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [.library(name: "ClasifySkins", targets: ["ClasifySkins"])],
    dependencies: [.package(path: "../ClasifyCore")],
    targets: [
        // Resources: the synthetic Click lab WAV, the About screen's capybara, CappyAI's own art, bundled (card BF). Skins load
        // nothing from the network or disk. SPIKE (CLA-101): the K.3D.7 textures, copied as they
        // are, because the front's alpha is a material id. CLA-196: the nano's (N.3D.1) too.
        .target(
            name: "ClasifySkins", dependencies: [.product(name: "ClasifyCore", package: "ClasifyCore")],
            // #1460: `dark-`: the same five for the iPhone's Dark Mode, with no white in the edge.
            resources: ["stand", "wave", "think", "boba", "sleep", "dark-stand", "dark-wave", "dark-think", "dark-boba", "dark-sleep"]
                .map { Resource.copy("Resources/about-hp-\($0).png") }
                + ["front", "back", "nano-front", "nano-back"].map { Resource.copy("Resources/k3d-\($0).png") }
                // Card BM, change 264: the service logos of Pick Your Music.
                + ["spotify", "apple-music", "local"].map { Resource.copy("Resources/logo-\($0).png") }
                // #1159: Dolby's own Dolby Atmos logo (665 x 95, black on clear), drawn tinted on Now Playing.
                + [Resource.copy("Resources/dolby-atmos.png")]
                // CLA-455: the iPhone's hold switch, Designer 3's rendered parts (6 px per point).
                + ["slot-invisible", "slot-black", "slot-silver", "slider-invisible", "slider-black", "slider-silver", "orange"]
                .map { Resource.copy("Resources/hold-\($0).png") }
                + [Resource.copy("Resources/Classic-Synthetic.wav")]),
        .testTarget(name: "ClasifySkinsTests", dependencies: ["ClasifySkins"]),
    ]
)
