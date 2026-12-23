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

    @Test func noFrameOfTheRetryDrawsTheSetupDevice() async throws {
        let model = Model(Self.cantReach())
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: 100, y: 100), size: Self.size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Scene(model: model))
        window.contentView?.wantsLayer = true
        window.orderFrontRegardless()
        defer { window.orderOut(nil); window.close() }
        try await BrightnessFadeTests.wait(0.5)
        let base = try #require(CoverEdgeTests.windowImage(window), "no window picture")
        save(base, "retry-0-cant-reach")
        let ground = CoverEdgeTests.Grey(base)

        // Center: the retry; 30 window reads while it loads, then the read fails again and 10
        // more reads. Counted reads, not a time: a slow runner still reads every step.
        var reads: [(time: Double, change: Double)] = []
        var worst: (change: Double, image: CGImage?) = (0, nil)
        let start = CACurrentMediaTime()
        model.state = Self.retried()
        for i in 0..<40 {
            if i == 30 { model.state = Self.failedAgain() }
            try await BrightnessFadeTests.wait(1.0 / 30)
            guard let image = CoverEdgeTests.windowImage(window) else { continue }
            let change = Self.deviceAreaChange(ground, CoverEdgeTests.Grey(image))
            reads.append((CACurrentMediaTime() - start, change))
            if change > worst.change { worst = (change, image) }
        }
        if let image = worst.image { save(image, "retry-1-most-changed") }
        print("Phone retry frames: \(reads.count), device area change max \(worst.change)")
        #expect(reads.count >= 36, "too few window reads: \(reads.count) of 40")
        // The device and its cable change the right half a lot (a split screen); text that stays
        // centered, or a phone loading look, does not.
        #expect(worst.change < 12, "a frame drew the setup device on the right (change \(worst.change))")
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
