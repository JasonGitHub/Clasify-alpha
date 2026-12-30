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


    /// Point 1: the main menu's places in the list-loading look, at once; never the setup screen.

    /// Point 4: a failed read (or offline) goes back to "Can’t reach"; Center retries again.

    /// Points 2 and 3: the read works: setup is done on the main menu, its rows arrive; no
    /// "You’re all set", and the playlists are not waited for (none answered here).

    /// The Mac is unchanged: its retry on the first read's error is the built one, with the
    /// setup screen's device and cable while it loads, and its main menu never draws shapes.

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

    /// Center, then the read works: 30 reads while it loads, 30 while the rows arrive and after.

    // MARK: The MATCH pictures (Pro Max, 3x)

    /// `retry-cant-reach/retry-cant-reach-<n>-<state>.png` in `SNAPSHOT_DIR`: Can’t reach, the
    /// retry loading, the rows mid-arrival, the main menu, and a retry that failed.

    // MARK: The inner album screen's Try Again

    /// The inner album screen (phone on its side) on its own "Can’t Reach Apple Music"
    /// (`InnerStatesTests.cantReach`). Its Try Again is the same `.select`; the reducer routes it
    /// to the inner read (`innerRetry`): the inner loading look, the front's frame untouched, so
    /// the setup device has no way in.

    func save(_ image: CGImage, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let folder = URL(fileURLWithPath: dir).appendingPathComponent("phone-retry")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try? png.write(to: folder.appendingPathComponent("\(name).png"))
        }
    }
}
