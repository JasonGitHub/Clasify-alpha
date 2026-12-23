import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1264 (P3, Jason in the Simulator, 02:12 JST 12-24): on the iPhone's "Can’t reach Apple Music"
/// screen after the first run, a Center press showed "the old mac screen", the setup screen with
/// the small device and its sync cable, for about a second. What Center does there (code read):
/// `Reducer+Input` `.select` on an error frame is the retry: the frame turns to loading and the
/// first read starts again (`fetch(.yourMusic)`). The first run's flow has already ended, so the
/// phone draws `.yourMusic` while it loads as the Mac's setup does: `PreviewScreen.of` gives the
/// device with the cable (`SyncCable.Plug.light`) and the screen splits, until the read fails
/// again and the error screen comes back.
///
/// These tests press Center there, as the reducer does, and check that the phone never draws the
/// setup device: in the state (`PreviewScreen.of`) and in every frame read back from a real
/// window while the retry runs and fails again.
@MainActor @Suite(.serialized) struct PhoneRetryNoSetupTests {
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

    /// The retry's read fails again at 121.
    static func failedAgain() -> AppState {
        var s = retried()
        _ = reduce(&s, .tracksLoaded(token: s.top.token, playlist: s.albumsList, tracks: nil), env(121))
        return s
    }

    @Test func theStartIsTheCantReachScreen() {
        let s = Self.cantReach()
        #expect(s.top.screen == .yourMusic && s.top.error && s.firstRun.exited, "not on the error screen: \(s.top)")
        #expect(Labels.message(for: s.top, in: s)?.title == "Can’t reach Apple Music")
        #expect(PreviewScreen.of(s.top.screen, in: s) == nil)
    }

    @Test func centerRetriesAndThePhoneShowsNoSetupDevice() {
        let s = Self.retried()
        // What Center does: the read starts again.
        #expect(s.top.screen == .yourMusic && s.top.loading && !s.top.error, "Center did not retry: \(s.top)")
        // The phone has no setup device and no cable on this screen (the Mac's setup look).
        let preview = PreviewScreen.of(s.top.screen, in: s)
        #expect(preview == nil, "the phone draws the setup device while it retries: \(String(describing: preview))")
        let again = Self.failedAgain()
        #expect(again.top.error && PreviewScreen.of(again.top.screen, in: again) == nil)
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

    /// The mean grey difference of two window reads in the setup device's place: the right half
    /// (where `SetupPreview` draws, x 150 to 300), from 30 % to 90 % of the height.
    static func deviceAreaChange(_ a: CoverEdgeTests.Grey, _ b: CoverEdgeTests.Grey) -> Double {
        guard a.width == b.width, a.height == b.height else { return 255 }
        let k = Double(a.width) / size.width
        let x0 = Int((Pocket.paneWidth + 20) * k), x1 = Int((Pocket.screenWidth - 10) * k)
        let y0 = Int(Double(a.height) * 0.3), y1 = Int(Double(a.height) * 0.9)
        var sum = 0.0, n = 0
        for y in stride(from: y0, to: y1, by: 2) {
            for x in stride(from: x0, to: x1, by: 2) { sum += abs(a[x, y] - b[x, y]); n += 1 }
        }
        return n > 0 ? sum / Double(n) : 255
    }

    /// Draws `start` in a real window, reads it, then reads `count` window frames, one each
    /// 1/30 s (counted reads, not a time: a slow runner still reads every step). Before read `i`
    /// the state becomes `step(i)` when it gives one. Returns each read's change in the device's
    /// place from the start, for the reads where `measured(i)` holds, and the most changed one.
    func frames(start: AppState, count: Int, step: (Int) -> AppState?, measured: (Int) -> Bool = { _ in true },
                name: String) async throws -> (reads: [Double], worst: Double) {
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
        let ground = CoverEdgeTests.Grey(base)
        var reads: [Double] = []
        var worst: (change: Double, image: CGImage?) = (0, nil)
        var last: CGImage?
        for i in 0..<count {
            if let next = step(i) { model.state = next }
            try await BrightnessFadeTests.wait(1.0 / 30)
            guard let image = CoverEdgeTests.windowImage(window) else { continue }
            last = image
            guard measured(i) else { continue }
            let change = Self.deviceAreaChange(ground, CoverEdgeTests.Grey(image))
            reads.append(change)
            if change > worst.change { worst = (change, image) }
        }
        if let image = worst.image { save(image, "\(name)-1-most-changed") }
        if let last { save(last, "\(name)-2-last") }
        print("Phone \(name) frames: \(reads.count) measured, device area change max \(worst.change)")
        return (reads, worst.change)
    }

    /// Center, then the read fails again: 30 reads while it loads, 10 after.
    @Test func noFrameOfTheRetryDrawsTheSetupDevice() async throws {
        let failed = Self.failedAgain()
        let run = try await frames(start: Self.cantReach(), count: 40, step: { i in
            i == 0 ? Self.retried() : i == 30 ? failed : nil
        }, name: "retry")
        #expect(run.reads.count >= 36, "too few window reads: \(run.reads.count) of 40")
        // The device and its cable change the right half a lot (a split screen); text that stays
        // centered, or a phone loading look, does not.
        #expect(run.worst < 12, "a frame drew the setup device on the right (change \(run.worst))")
    }

    // MARK: Center, and this time the read works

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

    /// What the phone shows after a retry that works, and whether it waits for Center: the state
    /// at once, and after each tick to 126 (no Center press).
    @Test func aRetryThatWorksShowsNoSetupDevice() {
        var s = Self.readWorked()
        print("Phone retry read worked: top \(s.top.screen) loading \(s.top.loading) error \(s.top.error) "
              + "setupDone \(s.setupDone) beatUntil \(s.beatUntil) preview \(String(describing: PreviewScreen.of(s.top.screen, in: s)))")
        var screens: [(Double, Screen, Bool)] = [(121, s.top.screen, PreviewScreen.of(s.top.screen, in: s) != nil)]
        for t in stride(from: 121.5, through: 126, by: 0.5) {
            _ = reduce(&s, .tick, Self.env(t))
            screens.append((t, s.top.screen, PreviewScreen.of(s.top.screen, in: s) != nil))
        }
        print("Phone retry read worked, screens by tick: \(screens.map { "\($0.0) \($0.1)\($0.2 ? " +device" : "")" })")
        let device = screens.filter { $0.2 }
        #expect(device.isEmpty, "the phone draws the setup device after a retry that works: \(device.map { "\($0.0) \($0.1)" })")
        #expect(s.top.screen == .main, "without Center the phone is still on \(s.top.screen) at 126")
    }

    /// The same in a real window: 30 reads while it loads, 30 after the read worked (the ticks
    /// do not run, so the screen stays as the read left it). Every one of the 60 is measured.
    @Test func noFrameOfARetryThatWorksDrawsTheSetupDevice() async throws {
        let worked = Self.readWorked()
        let run = try await frames(start: Self.cantReach(), count: 60, step: { i in
            i == 0 ? Self.retried() : i == 30 ? worked : nil
        }, name: "retry-worked")
        #expect(run.reads.count >= 54, "too few window reads: \(run.reads.count) of 60")
        #expect(run.worst < 12, "a frame drew the setup device on the right (change \(run.worst))")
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
