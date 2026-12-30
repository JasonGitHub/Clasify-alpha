import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1264 (P3, Jason in the Simulator, 02:12 JST 12-24): on the iPhone's "Can’t reach Apple Music"
/// screen after the first run, a Center press showed "the old mac screen", the setup screen with
/// the small device and its sync cable. The retry turned the frame to `.yourMusic` loading, which
/// the phone drew as the Mac's setup (`PreviewScreen.of` gave the device with the cable, the screen
/// split), and a read that worked went on to the Mac's "You’re all set".
///
/// The fix (Jason's OK 15:25 JST 12-24, spec design-review/iphone-cx/retry-cant-reach): Center
/// shows the main menu's places in the built list-loading look (row shapes, sweep, empty cover,
/// "myPod"); a read that works lets the rows arrive; a failed read goes back to "Can’t reach".
/// These tests check the states, every frame read back from a real window, the Mac (unchanged),
/// and save the MATCH pictures (Pro Max, 3x) when `SNAPSHOT_DIR` is set.
@MainActor @Suite(.serialized, .windowTurn) struct PhoneRetryNoSetupTests {
    static func env(_ now: Double) -> Dependencies { Dependencies(now: { now }, random: { _ in 0 }) }

    /// The phone on "Can’t reach Apple Music": Hello, Allow, the first read fails at 105, the
    /// writing ends at 107.95 and the built error screen stays (as `FirstRunTests`).
    static func cantReach() -> AppState {
        var s = AppState(platform: .phone)
        s.service = .appleMusic
        _ = reduce(&s, .libraryWords(.appleMusic), env(100))
        _ = reduce(&s, .launch, env(100))
        _ = reduce(&s, .restored(token: 1, ok: false), env(100))
        _ = reduce(&s, .select, env(101))  // Hello: the Apple Music login starts
        _ = reduce(&s, .authDone(token: s.top.token, ok: true), env(103))
        _ = reduce(&s, .tracksLoaded(token: s.top.token, playlist: s.albumsList, tracks: nil), env(105))
        _ = reduce(&s, .tick, env(107.95))
        return s
    }

    /// Center on it at 120: the retry.
    static func retried() -> AppState {
        var s = cantReach()
        _ = reduce(&s, .select, env(120))
        return s
    }

    /// The retry's read fails at 121.
    static func failedAgain() -> AppState {
        var s = retried()
        _ = reduce(&s, .tracksLoaded(token: s.top.token, playlist: s.albumsList, tracks: nil), env(121))
        return s
    }

    /// A small library: 30 songs in 6 albums (made-up names).
    static let songs: [Track] = (0..<30).map { i in
        Track(id: "t\(i)", title: "Song \(i)", artist: "Artist \(i % 6)", duration: 200, coverID: "c\(i % 6)",
              album: Album(id: "applemusic:album:\(i % 6)", name: "Album \(i % 6)", artist: "Artist \(i % 6)"))
    }

    /// The retry's read works at 121.
    static func readWorked() -> AppState {
        var s = retried()
        _ = reduce(&s, .tracksLoaded(token: s.top.token, playlist: s.albumsList, tracks: songs), env(121))
        return s
    }

    // MARK: The states

    @Test func theStartIsTheCantReachScreen() {
        let s = Self.cantReach()
        #expect(s.top.screen == .yourMusic && s.top.error && s.firstRun.exited, "not on the error screen: \(s.top)")
        #expect(Labels.message(for: s.top, in: s)?.title == "Can’t reach Apple Music")
        #expect(PreviewScreen.of(s.top.screen, in: s) == nil)
    }

    /// Point 1: the main menu's places in the list-loading look, at once; never the setup screen.
    @Test func centerShowsTheMenusPlacesInTheLoadingLook() {
        let s = Self.retried()
        #expect(s.top.screen == .main && s.top.loading && !s.top.error, "Center did not show the loading menu: \(s.top)")
        #expect(!s.setupDone && s.firstRun.retried)
        #expect(PocketList.retryMenu(s.top, in: s) && PocketList.drawsShapes(s.top, in: s))
        // One shape per menu row (7), at the menu's row places; the title is the menu's.
        #expect(s.rows(for: s.top).count == 7, "menu rows: \(s.rows(for: s.top))")
        #expect(Labels.title(s.top.screen, in: s) == "myPod")
        let preview = PreviewScreen.of(s.top.screen, in: s)
        #expect(preview == nil, "the phone draws the setup device while it retries: \(String(describing: preview))")
    }

    /// Point 4: a failed read (or offline) goes back to "Can’t reach"; Center retries again.
    @Test func aFailedRetryGoesBackToCantReachAndCenterRetriesAgain() {
        var s = Self.failedAgain()
        #expect(s.top.screen == .yourMusic && s.top.error && !s.top.loading, "\(s.top)")
        #expect(Labels.message(for: s.top, in: s)?.title == "Can’t reach Apple Music")
        #expect(PreviewScreen.of(s.top.screen, in: s) == nil && !s.setupDone)
        _ = reduce(&s, .select, Self.env(130))
        #expect(s.top.screen == .main && s.top.loading, "the second Center: \(s.top)")

        var offline = Self.retried()
        offline.offline = true
        _ = reduce(&offline, .tracksLoaded(token: offline.top.token, playlist: offline.albumsList, tracks: Self.songs), Self.env(121))
        #expect(offline.top.screen == .yourMusic && offline.top.error && !offline.setupDone, "offline: \(offline.top)")
    }

    /// Points 2 and 3: the read works: setup is done on the main menu, its rows arrive; no
    /// "You’re all set", and the playlists are not waited for (none answered here).
    @Test func aRetryThatWorksEndsOnTheMainMenu() {
        var s = Self.readWorked()
        #expect(s.top.screen == .main && !s.top.loading && !s.top.error && s.setupDone, "\(s.top)")
        #expect(!PocketList.drawsShapes(s.top, in: s) && PocketList.retryMenu(s.top, in: s))  // the rows arrive
        #expect(s.beatUntil == 0, "a beat (\"You’re all set\") runs")
        for t in stride(from: 121.5, through: 126, by: 0.5) {
            _ = reduce(&s, .tick, Self.env(t))
            #expect(s.top.screen == .main && PreviewScreen.of(s.top.screen, in: s) == nil, "\(t): \(s.top.screen)")
        }
    }

    /// The Mac is unchanged: its retry on the first read's error is the built one, with the
    /// setup screen's device and cable while it loads, and its main menu never draws shapes.
    @Test func theMacKeepsItsBuiltRetry() {
        var mac = AppState(platform: .mac)
        mac.service = .appleMusic
        _ = reduce(&mac, .libraryWords(.appleMusic), Self.env(100))
        var frame = Frame(screen: .yourMusic, token: 1)
        frame.error = true
        mac.stack = [frame]
        _ = reduce(&mac, .select, Self.env(120))
        #expect(mac.top.screen == .yourMusic && mac.top.loading && !mac.firstRun.retried, "\(mac.top)")
        #expect(PreviewScreen.of(mac.top.screen, in: mac)?.cable == SyncCable.Plug.light)
        #expect(!PocketList.retryMenu(Frame(screen: .main, loading: true), in: mac))
        #expect(!PocketList.drawsShapes(Frame(screen: .main, loading: true), in: mac))
    }

    // MARK: Every frame, in a real window

    final class Model: ObservableObject {
        @Published var state: AppState
        init(_ state: AppState) { self.state = state }
    }

    struct Scene: View {
        @ObservedObject var model: Model
        var body: some View {
            PocketScreen(state: model.state, bezel: false)
                .environment(\.pocketMeasures, .phone)
                .frame(width: Pocket.screenWidth, height: PocketMeasures.phone.screenHeight, alignment: .topLeading)
                .clipped()
        }
    }

    static var size: CGSize { CGSize(width: Pocket.screenWidth, height: PocketMeasures.phone.screenHeight) }

    /// The share of dark pixels (grey under 70) in the setup device's place: the right half
    /// (x 170 to 290), 30 % to 90 % of the height. The setup device fills about 40 % of it
    /// (red run: 0.396); the "Can’t reach" screen 0.8 %, the main menu's empty cover none.
    static func deviceDark(_ g: CoverEdgeTests.Grey) -> Double {
        let k = Double(g.width) / size.width
        let x0 = Int(170 * k), x1 = Int(290 * k)
        let y0 = Int(Double(g.height) * 0.3), y1 = Int(Double(g.height) * 0.9)
        var dark = 0, n = 0
        for y in stride(from: y0, to: y1, by: 2) {
            for x in stride(from: x0, to: x1, by: 2) { dark += g[x, y] < 70 ? 1 : 0; n += 1 }
        }
        return n > 0 ? Double(dark) / Double(n) : 1
    }

    /// Draws `start` in a real window, then reads `count` window frames, one each 1/30 s
    /// (counted reads, not a time: a slow runner still reads every step). Before read `i` the
    /// state becomes `step(i)` when it gives one. Returns each read's dark share in the device's
    /// place and the darkest read.
    func frames(start: AppState, count: Int, step: (Int) -> AppState?, name: String) async throws -> (reads: [Double], worst: Double) {
        let model = Model(start)
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: 100, y: 100), size: Self.size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Scene(model: model))
        window.contentView?.wantsLayer = true
        window.orderFrontRegardless()
        defer { window.orderOut(nil); window.close() }
        try await BrightnessFadeTests.wait(0.5)
        let base = try #require(CoverEdgeTests.windowImage(window), "no window picture")
        save(base, "\(name)-0-start")
        var reads: [Double] = [Self.deviceDark(CoverEdgeTests.Grey(base))]
        var worst: (dark: Double, image: CGImage?) = (reads[0], base)
        var last: CGImage?
        for i in 0..<count {
            if let next = step(i) { model.state = next }
            try await BrightnessFadeTests.wait(1.0 / 30)
            guard let image = CoverEdgeTests.windowImage(window) else { continue }
            last = image
            let dark = Self.deviceDark(CoverEdgeTests.Grey(image))
            reads.append(dark)
            if dark > worst.dark { worst = (dark, image) }
        }
        if let image = worst.image { save(image, "\(name)-1-darkest") }
        if let last { save(last, "\(name)-2-last") }
        print("Phone \(name) frames: \(reads.count) read, device place dark share max \(worst.dark)")
        return (reads, worst.dark)
    }

    /// Center, then the read fails: 30 reads while it loads, 10 after.
    @Test func noFrameOfTheRetryDrawsTheSetupDevice() async throws {
        let failed = Self.failedAgain()
        let run = try await frames(start: Self.cantReach(), count: 40, step: { i in
            i == 0 ? Self.retried() : i == 30 ? failed : nil
        }, name: "retry")
        #expect(run.reads.count >= 37, "too few window reads: \(run.reads.count) of 41")
        #expect(run.worst < 0.1, "a frame drew the setup device (dark share \(run.worst))")
    }

    /// Center, then the read works: 30 reads while it loads, 30 while the rows arrive and after.
    @Test func noFrameOfARetryThatWorksDrawsTheSetupDevice() async throws {
        let worked = Self.readWorked()
        let run = try await frames(start: Self.cantReach(), count: 60, step: { i in
            i == 0 ? Self.retried() : i == 30 ? worked : nil
        }, name: "retry-worked")
        #expect(run.reads.count >= 55, "too few window reads: \(run.reads.count) of 61")
        #expect(run.worst < 0.1, "a frame drew the setup device (dark share \(run.worst))")
    }

    // MARK: The MATCH pictures (Pro Max, 3x)

    /// `retry-cant-reach/retry-cant-reach-<n>-<state>.png` in `SNAPSHOT_DIR`: Can’t reach, the
    /// retry loading, the rows mid-arrival, the main menu, and a retry that failed.
    @Test func matchPictures() throws {
        let shots = PocketSnapshotTests()
        let phone = PocketSnapshotTests.phones[2]
        #expect(phone.name == "pro-max")
        let worked = Self.readWorked()
        let pictures: [(String, AppState, Double?)] = [
            ("1-cant-reach", Self.cantReach(), nil),
            ("2-retry-loading", Self.retried(), nil),
            ("3-mid-arrival", worked, 0.12),
            ("4-main-menu", worked, nil),
            ("5-retry-failed", Self.failedAgain(), nil),
        ]
        // The clock well after Hello's opening (Hello at 100): a time before it draws the phone
        // still dark (`FirstRunOpening`). 200.6: the sweep at 40 % of its pass.
        for (name, state, age) in pictures {
            let shot = try shots.renderLoading(state, phone, "retry-cant-reach/retry-cant-reach-\(name).png",
                                               time: 200.6, age: age, scale: 3)
            #expect(shot.pixelsWide == Int(phone.size.width) * 3, "\(name)")
        }
    }

    // MARK: The inner album screen's Try Again

    /// The inner album screen (phone on its side) on its own "Can’t Reach Apple Music"
    /// (`InnerStatesTests.cantReach`). Its Try Again is the same `.select`; the reducer routes it
    /// to the inner read (`innerRetry`): the inner loading look, the front's frame untouched, so
    /// the setup device has no way in.
    @Test func theInnerAlbumScreensTryAgainShowsNoSetupDevice() {
        var s = InnerStatesTests.cantReach()
        #expect(s.platform == .phone && s.innerLook == .cantReach, "not on the inner Can’t Reach: \(s.innerLook)")
        let front = s.stack
        _ = reduce(&s, .select, InnerStatesTests.at(103))
        #expect(s.innerLook == .loading, "Try Again did not read again: \(s.innerLook)")
        #expect(s.stack == front, "Try Again changed the front screens: \(s.top)")
        #expect(PreviewScreen.of(s.top.screen, in: s) == nil)
        _ = reduce(&s, .tracksLoaded(token: s.inner.load?.token ?? -1, playlist: Playlist.libraryID, tracks: nil),
                   InnerStatesTests.at(104))
        #expect(s.innerLook == .cantReach && PreviewScreen.of(s.top.screen, in: s) == nil)
    }

    func save(_ image: CGImage, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let folder = URL(fileURLWithPath: dir).appendingPathComponent("phone-retry")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try? png.write(to: folder.appendingPathComponent("\(name).png"))
        }
    }
}
