// swift-tools-version: 6.0
import PackageDescription

// The skins: SwiftUI views that render AppState and send input actions. They hold no logic.
// A package of its own, so `swift test` runs their snapshot tests on macOS without the app.

/// The pictures `Resources/<prefix><name>.png`, copied as they are.
func pictures(_ prefix: String, _ names: [String]) -> [Resource] { names.map { .copy("Resources/\(prefix)\($0).png") } }

// One statement for each group: the whole list as one expression is too much for the type check.
// Resources: the synthetic Click lab WAV, the About screen's capybara, CappyAI's own art, bundled (card BF). Skins load
// nothing from the network or disk. SPIKE (CLA-101): the K.3D.7 textures, copied as they
// are, because the front's alpha is a material id. CLA-196: the nano's (N.3D.1) too.
var resources: [Resource] = [.copy("Resources/Classic-Synthetic.wav")]
// #1460: `dark-`: the same five for the iPhone's Dark Mode, with no white in the edge.
resources += pictures("about-hp-", ["stand", "wave", "think", "boba", "sleep", "dark-stand", "dark-wave", "dark-think", "dark-boba", "dark-sleep"])
resources += pictures("k3d-", ["front", "back", "nano-front", "nano-back"])
// Card BM, change 264: the service logos of Pick Your Music.
resources += pictures("logo-", ["spotify", "apple-music", "local"])
// #1159: Dolby's own Dolby Atmos logo (665 x 95, black on clear), drawn tinted on Now Playing.
resources += pictures("", ["dolby-atmos"])
// CLA-455: the iPhone's hold switch, Designer 3's rendered parts (6 px per point).
resources += pictures("hold-", ["slot-invisible", "slot-black", "slot-silver", "slot-white", "slider-invisible", "slider-black", "slider-silver", "slider-white", "orange", "orange-silver"])

let package = Package(
    name: "ClasifySkins",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [.library(name: "ClasifySkins", targets: ["ClasifySkins"])],
    dependencies: [.package(path: "../ClasifyCore")],
    targets: [
        .target(
            name: "ClasifySkins", dependencies: [.product(name: "ClasifyCore", package: "ClasifyCore")],
            resources: resources),
        .testTarget(name: "ClasifySkinsTests", dependencies: ["ClasifySkins"]),
    ]
)
