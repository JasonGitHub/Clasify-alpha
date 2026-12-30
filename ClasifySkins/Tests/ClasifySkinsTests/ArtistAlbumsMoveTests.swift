import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-406: a press on an artist slides its albums into the list pane, and MENU slides them out. The
/// covers beside the pane stay as they are ("All" keeps the artist's covers). Stills check the screen
/// before and after (`ArtistAlbumsSnapshotTests`); these tests read a real window through the whole
/// move, in White and in Dark. Made-up names and drawn covers only.
@MainActor @Suite(.serialized, .windowTurn) struct ArtistAlbumsMoveTests {
    final class Model: ObservableObject {
        @Published var state: AppState
        init(_ state: AppState) { self.state = state }
    }

    static let size = CGSize(width: Pocket.screenWidth, height: PocketMeasures.phone.screenHeight)
    /// As `DarkModeWindowTests`: a push over ten hours, on a clock that the test steps, so what SwiftUI
    /// moves on the wall clock stays at its start.
    static let pushTime = 36_000.0, steps = 24

    struct Scene: View {
        @ObservedObject var model: Model
        let driver: MoveDriver
        let art: Artwork
        let push: Double

        var measures: PocketMeasures {
            var m = PocketMeasures.phone
            m.push = PushTiming(time: push, curve: PushTiming.phone.curve)
            return m
        }

        var body: some View {
            PocketScreen(state: model.state, bezel: false)
                .environment(\.pocketPalette, .set(model.state.phoneLook))
                .environment(\.pocketMeasures, measures)
                .environment(\.moveDriver, driver)
                .environment(\.moveMarker, { AnyView(Color(red: 1, green: 0, blue: 0)) })
                .environment(\.artwork, art)
                .environment(\.reduceMotionOverride, false)
                .environment(\.animationTime, 1)  // the covers and the long names hold still
                .frame(width: ArtistAlbumsMoveTests.size.width, height: ArtistAlbumsMoveTests.size.height, alignment: .topLeading)
                .clipped()
        }
    }

    /// One window read, in the screen's units.
    struct Read {
        /// The left edge of a list part way in the pane; nil: none.
        let marker: Double?
        /// The covers' pixels, right of the pane and its shadow.
        let covers: [UInt8]
        /// The share of the pane under the title that is text, and that is as light as the White glass.
        let text: Double, light: Double

        @MainActor init(_ image: CGImage, _ look: ScreenGlass) throws {
            let bytes = try #require(K3DRimTests.rgba(image, image.width, image.height))
            let k = Double(image.width) / ArtistAlbumsMoveTests.size.width, width = image.width
            var marker: Double?
            for y in Int(19 * k)..<Int(21 * k) {
                for x in Int(10 * k)..<Int(145 * k) {
                    let p = (y * width + x) * 4
                    if Int(bytes[p]) - Int(max(bytes[p + 1], bytes[p + 2])) > 60 { marker = min(marker ?? .infinity, Double(x) / k) }
                }
            }
            self.marker = marker
            let box = CGRect(x: 170 * k, y: 2 * k, width: 126 * k, height: 278 * k).integral
            let cut = try #require(image.cropping(to: box))
            covers = try #require(K3DRimTests.rgba(cut, cut.width, cut.height))
            var text = 0, light = 0, all = 0
            for y in Int(24 * k)..<Int(280 * k) {
                for x in Int(2 * k)..<Int(146 * k) {
                    let p = (y * width + x) * 4
                    let (r, g, b) = (Int(bytes[p]), Int(bytes[p + 1]), Int(bytes[p + 2]))
                    let grey = (r + g + b) / 3
                    all += 1
                    if grey > 225 { light += 1 }
                    guard b - r < 50 else { continue }  // the selection bar
                    if look == .dark ? grey > 150 : grey < 120 { text += 1 }
                }
            }
            self.text = Double(text) / Double(all)
            self.light = Double(light) / Double(all)
        }
    }

    @MainActor final class Rig {
        let model: Model
        let driver = MoveDriver()
        let window: NSWindow

        init(_ state: AppState, _ art: Artwork, push: Double) {
            model = Model(state)
            window = TestWindow.open(size: ArtistAlbumsMoveTests.size, Scene(model: model, driver: driver, art: art, push: push))
        }

        func close() { window.orderOut(nil); window.close() }

        func image() throws -> CGImage { try #require(CoverEdgeTests.windowImage(window), "no window picture") }

        /// The real clock for `seconds`.
        func run(_ seconds: Double) async throws {
            let end = CACurrentMediaTime() + seconds
            repeat {
                driver.tick(at: CACurrentMediaTime())
                try await BrightnessFadeTests.wait(1.0 / 60)
            } while CACurrentMediaTime() < end
        }

        /// The move to `state` on the stepped clock: one read for each step, from its start to its end.
        func move(to state: AppState) async throws -> [Read] {
            model.state = state
            var clock: Double?, waits = 0, out: [Read] = []
            while out.count <= ArtistAlbumsMoveTests.steps {
                if let c = clock {
                    clock = c + ArtistAlbumsMoveTests.pushTime / Double(ArtistAlbumsMoveTests.steps)
                } else if let begun = driver.moves.first(where: { $0.seq == state.navSeq }) {
                    clock = max(begun.start, driver.now)
                } else {
                    waits += 1
                    try #require(waits < 120, "the move did not begin")
                }
                driver.tick(at: clock ?? CACurrentMediaTime())
                try await BrightnessFadeTests.wait(1.0 / 30)
                if clock != nil { out.append(try Read(try image(), state.phoneLook)) }
            }
            return out
        }
    }

    /// Artists with the artist selected, and its albums on "All".
    static func screens(_ look: ScreenGlass) -> (artists: AppState, albums: AppState) {
        let shots = ArtistAlbumsSnapshotTests()
        var library = shots.library(ArtistAlbumsSnapshotTests.few)
        library.phoneLook = look
        return (shots.artists(library), shots.albums(library))
    }

    /// `to` as the reducer gives it after a move from `from`: a push or a pop between two half screens.
    static func after(_ from: AppState, _ to: AppState, forward: Bool) -> AppState {
        var s = to
        s.navSeq = from.navSeq + 1
        s.navForward = forward
        s.navMove = .push
        return s
    }

    /// In each read of the press and of MENU: the covers have the pixels they had at rest, the pane has
    /// names, and in Dark no light frame shows. The control: another album's cover is another picture.

    /// When the move is over, nothing of the old list is left: the window is the one of a phone that
    /// opened on that screen.
}
