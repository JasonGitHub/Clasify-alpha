import AppKit
@testable import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-415: at an app start a second cover came in part of the way over the song's cover on the iPhone's
/// main menu and was gone again (a recording: the last fade starts 0.08 s after the second cover's). The steps of a
/// start, through the reducer, on the real screen in a window: the last run's cover shows, the last song
/// comes back, and the Albums list lands (its covers are blue). `LaunchCoversTests` in the core has the orders.
@MainActor @Suite(.serialized, .windowTurn) struct MainCoverGhostTests {
    final class Model: ObservableObject {
        @Published var state: AppState
        init(_ state: AppState) { self.state = state }
        func send(_ action: Action, at now: Double) {
            _ = reduce(&state, action, Dependencies(now: { now }, random: { _ in 0 }))
        }
    }

    struct Scene: View {
        @ObservedObject var model: Model
        let red: CGImage, blue: CGImage
        var body: some View {
            let red = red, blue = blue
            PocketScreen(state: model.state, bezel: false)
                .environment(\.pocketMeasures, .phone)
                .environment(\.reduceMotionOverride, false)  // the CI Mac has Reduce Motion on
                .environment(\.artwork, Artwork { $0.contains("red") ? red : blue })
                .frame(width: Pocket.screenWidth, height: PocketMeasures.phone.screenHeight, alignment: .topLeading)
                .clipped()
        }
    }

    static let list = "applemusic:playlist:A"
    static func cover(_ name: String, _ size: Int) -> String { "https://is1-ssl.mzstatic.com/\(name)/\(size).jpg" }
    static func song(_ i: Int, _ color: String) -> ClasifyCore.Track {
        ClasifyCore.Track(id: "applemusic:song:\(i)", title: "Song \(i)", artist: "Artist", duration: 200,
                          coverID: cover("\(color)\(i)", 300), album: Album(id: "applemusic:album:l.\(i)", name: "Album \(i)", artist: "Artist"),
                          largeCoverID: cover("\(color)\(i)", 800))
    }

    /// An app start, signed in again, before any answer: the last run's cover (red) shows.
    static func started() -> AppState {
        var s = AppState(platform: .phone)
        s.setupDone = true; s.service = .appleMusic; s.words = .appleMusic
        s.resumeWaiting = ResumeSpot(service: .appleMusic, list: list, track: song(0, "red").id, t: 5)
        let env = Dependencies(now: { 200 }, random: { _ in 0 })
        _ = reduce(&s, .coversRemembered([RememberedCover(coverID: cover("red0", 300), largeCoverID: cover("red0", 800))]), env)
        _ = reduce(&s, .launch, env)
        _ = reduce(&s, .restored(token: s.authAttempt, ok: true), env)
        return s
    }

    /// Red and blue in the middle of the covers, low, under the gloss.
    static func color(_ image: CGImage) -> (red: Int, blue: Int) {
        guard let p = K3DRimTests.rgba(image, image.width, image.height) else { return (-1, -1) }
        let at = (image.height * 4 / 5 * image.width + image.width * 3 / 4) * 4
        return (Int(p[at]), Int(p[at + 2]))
    }

    /// What happens after the last run's cover shows. `sets`: with no reducer step, the panel gets another
    /// set and the song's cover again, as before the fix: with the panel of build 193 on (`listFirst`)
    /// or the one before it.
    enum Start: Equatable, Sendable { case onlyTheSong, albumsAfterTheSong, albumsBeforeTheSong, sets(listFirst: Bool) }

    /// `blue`: the most of the other cover in a read. `pans`: how often a pan of the red cover began.
    static func run(_ start: Start) async throws -> (blue: Int, pans: Int) {
        let red = try #require(PocketSnapshotTests.solidImage(red: 1, green: 0, blue: 0))
        let blue = try #require(PocketSnapshotTests.solidImage(red: 0, green: 0, blue: 1))
        let model = Model(started())
        if start == .sets(listFirst: false) { model.state.listFirstOff = true }
        try #require(model.state.mainArt.count == 1 && model.state.features.listFirst == (start != .sets(listFirst: false)))
        let window = TestWindow.open(size: CGSize(width: Pocket.screenWidth, height: PocketMeasures.phone.screenHeight),
                                     Scene(model: model, red: red, blue: blue))
        defer { window.orderOut(nil); window.close() }
        try await BrightnessFadeTests.wait(1)
        let first = color(try #require(CoverEdgeTests.windowImage(window)))
        try #require(first.red > 200 && first.blue < 15, "the last run's cover: \(first)")
        // With Reduce Motion on no cover pans, and this check would prove nothing.
        var began = pans(of: red, in: window.contentView)
        try #require(began.count == 1, "one cover that pans: \(began)")

        func song(at now: Double) {
            model.send(.resumeRead(list: list, track: Self.song(0, "red").id, tracks: [Self.song(0, "red")]), at: now)
        }
        func albums(at now: Double) throws {
            let token = try #require(model.state.artReads[Playlist.libraryID])
            model.send(.artTracksRead(token: token, playlist: Playlist.libraryID, tracks: (1..<12).map { Self.song($0, "blue") }), at: now)
        }
        switch start {
        case .onlyTheSong: song(at: 201)
        case .albumsAfterTheSong:
            song(at: 201)
            try await BrightnessFadeTests.wait(0.2)
            try albums(at: 201.2)
        case .albumsBeforeTheSong:
            try albums(at: 201)
            try await BrightnessFadeTests.wait(0.2)
            song(at: 201.2)
        case .sets: model.state.mainArt = (1..<9).map { Self.song($0, "blue") }
        }
        try await BrightnessFadeTests.wait(0.2)
        let reads = try await BrightnessFadeTests.samples(window, until: 1.2) {
            if case .sets = start { model.state.mainArt = [Self.song(0, "red")] } else { model.send(.tick, at: 201.6) }
            began.formUnion(pans(of: red, in: window.contentView))
        }
        began.formUnion(pans(of: red, in: window.contentView))
        let system = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        print("CLA-415 \(start): system Reduce Motion \(system), the views got false; pans of the song's cover \(began.count); red and blue "
            + reads.map { String(format: "%.2f s ", $0.elapsed) + "\(color($0.image))" }.joined(separator: "; "))
        let end = color(try #require(reads.last).image)
        #expect(end.red > 200 && end.blue < 15, "at the end the song's cover: \(end)")
        if case .sets(let on) = start { save(reads[1].image, "main-cover-ghost-\(on ? "193" : "192")") }
        return (reads.map { color($0.image).blue }.max() ?? 0, began.count)
    }

    /// When each pan of `image` under `view` began.
    static func pans(of image: CGImage, in view: NSView?) -> Set<Double> {
        guard let view else { return [] }
        var found = view.subviews.reduce(into: Set<Double>()) { $0.formUnion(pans(of: image, in: $1)) }
        if let pan = view as? PanView, let contents = pan.cover.contents, (contents as AnyObject) === (image as AnyObject),
           let move = pan.cover.animation(forKey: "pan") { found.insert((move.beginTime * 1000).rounded()) }
        return found
    }

    static func save(_ image: CGImage, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
            .write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    /// The check sees the fault: another set for 0.2 s shows its cover, and the pan begins again.
    @Test func anotherSetForAMomentShowsAndRestartsThePan() async throws {
        let ghost = try await Self.run(.sets(listFirst: true))
        #expect(ghost.blue > 40 && ghost.pans == 2, "\(ghost)")
        _ = try await Self.run(.sets(listFirst: false))  // the panel before build 193, for the print
    }

    @Test(arguments: [Start.onlyTheSong, .albumsAfterTheSong, .albumsBeforeTheSong])
    func theSongsCoverStaysAndItsPanGoesOn(start: Start) async throws {
        let shown = try await Self.run(start)
        #expect(shown.blue < 15 && shown.pans == 1, "\(shown)")
    }
}
