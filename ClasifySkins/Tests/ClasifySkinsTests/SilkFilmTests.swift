import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1203 DRAFT (do not merge): the film for Designer 2 and Jason. A normal Allow (Hello's 3.75 s),
/// today's silk and way B, from 1 s before Allow to 7 s after it, 30 frames a second, 3x, the
/// phone's screen only. Frames go to SNAPSHOT_DIR/silk-film/{today,wayB}/NNN.png.
@Suite @MainActor struct SilkFilmTests {
    let shots = FirstMusicSnapshotTests()

    func allowed(at allow: Double) -> AppState {
        var s = AppState(platform: .phone)
        s.service = .appleMusic
        let env = { (now: Double) in Dependencies(now: { now }, random: { _ in 0 }) }
        _ = reduce(&s, .libraryWords(.appleMusic), env(99))
        _ = reduce(&s, .launch, env(100))
        _ = reduce(&s, .restored(token: 1, ok: false), env(100))
        _ = reduce(&s, .select, env(101))
        _ = reduce(&s, .authDone(token: s.top.token, ok: true), env(allow))
        let ids = FirstMusicSnapshotTests.ids
        _ = reduce(&s, .firstRunCovers(ids.map { FirstRunAlbum(cover: $0) }), env(allow + 0.5))
        let songs = ids.enumerated().map { Track(id: "t\($0.offset)", title: "Song \($0.offset)", artist: "Artist", duration: 200, coverID: $0.element) }
        _ = reduce(&s, .tracksLoaded(token: s.top.token, playlist: s.albumsList, tracks: songs), env(allow + 1))
        return s
    }

    func render(_ state: AppState, at time: Double, wayB: Bool, to path: String) throws {
        // Run e380451: after about 320 renders in one test every picture came out empty, so each
        // render frees its pictures at once, and the film is cut into parts.
        try autoreleasepool { try renderOnce(state, at: time, wayB: wayB, to: path) }
    }

    func renderOnce(_ state: AppState, at time: Double, wayB: Bool, to path: String) throws {
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, FirstMusicSnapshotTests.safe)
            .environment(\.animationTime, time)
            .environment(\.artwork, FirstMusicSnapshotTests.artwork)
            .environment(\.silkWayB, wayB)
            .frame(width: FirstMusicSnapshotTests.proMax.width, height: FirstMusicSnapshotTests.proMax.height)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = 3
        var image = try #require(renderer.cgImage)
        let look = PhoneLook(size: FirstMusicSnapshotTests.proMax, safe: FirstMusicSnapshotTests.safe,
                             screenHeight: PocketMeasures.phone.screenHeight)
        image = try #require(image.cropping(to: look.screen.applying(CGAffineTransform(scaleX: 3, y: 3)).integral))
        let bitmap = NSBitmapImageRep(cgImage: image)
        #expect(bitmap.colorAt(x: 4, y: 4)?.alphaComponent == 1, "an empty picture at \(time)")
        let png = try #require(bitmap.representation(using: .png, properties: [:]))
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try png.write(to: url)
    }

    static var allow: Double { 100 + FirstHello.opening + 3.75 }

    /// The film in 9 parts of 27 frames (241 frames, 30 a second, from 1 s before Allow).
    @Test(arguments: 0..<9)
    func theFilm(part: Int) throws {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let allow = Self.allow
        let s = allowed(at: allow), before = allowedBefore()
        #expect(s.firstRun.startAt == allow)
        for i in (part * 27)..<min(part * 27 + 27, 241) {
            let time = allow - 1 + Double(i) / 30
            let state = time < allow ? before : s
            let name = String(format: "%03d.png", i)
            try render(state, at: time, wayB: false, to: "\(dir)/silk-film/today/\(name)")
            try render(state, at: time, wayB: true, to: "\(dir)/silk-film/wayB/\(name)")
        }
    }

    /// The strip: -2f, -1f, +1f, +2f around Allow (120 Hz), then 0.5 s steps to 7 s.
    @Test func theStrip() throws {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let allow = Self.allow
        let s = allowed(at: allow), before = allowedBefore()
        let strip: [(String, Double)] = [("-2f", -2.0 / 120), ("-1f", -1.0 / 120), ("+1f", 1.0 / 120), ("+2f", 2.0 / 120)]
            + (1...14).map { (String(format: "+%.1fs", Double($0) / 2), Double($0) / 2) }
        for (name, dt) in strip {
            let state = dt < 0 ? before : s
            try render(state, at: allow + dt, wayB: false, to: "\(dir)/silk-film/strip/today/\(name).png")
            try render(state, at: allow + dt, wayB: true, to: "\(dir)/silk-film/strip/wayB/\(name).png")
        }
    }

    /// Hello with the press at 101, before Allow.
    func allowedBefore() -> AppState {
        var s = AppState(platform: .phone)
        s.service = .appleMusic
        let env = { (now: Double) in Dependencies(now: { now }, random: { _ in 0 }) }
        _ = reduce(&s, .libraryWords(.appleMusic), env(99))
        _ = reduce(&s, .launch, env(100))
        _ = reduce(&s, .restored(token: 1, ok: false), env(100))
        _ = reduce(&s, .select, env(101))
        return s
    }
}
