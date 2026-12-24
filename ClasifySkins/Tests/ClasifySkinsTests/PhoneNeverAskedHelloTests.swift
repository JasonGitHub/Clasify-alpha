import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1289 (Jason's build OK 16:27 JST 12-24, mock chip "12 · Never asked"): a set-up iPhone that
/// was never asked for Apple Music access. Before: the launch's failed restore showed the login
/// screen with Spotify's words (#1290's picture). Now: the built first-run Hello, and after the
/// center press and Allow, "Music". MATCH pictures `phone-pro-max-never-asked-launch.png` and
/// `phone-pro-max-never-asked-allowed.png`.
extension PocketSnapshotTests {
    @Test func theNeverAskedPhoneShowsHelloThenMusic() throws {
        try AppState.$firstRunFadeOn.withValue(true) {
            var s = phoneLibrary()
            s.setupDone = true; s.signedIn = false; s.restoring = false
            s.stack = [Frame(screen: .login)]  // before `.launch`
            let env = Dependencies(now: { 1 }, random: { _ in 0 })
            _ = reduce(&s, .launch, env)
            _ = reduce(&s, .restored(token: s.authAttempt, ok: false), env)  // never asked: the restore fails
            let phone = try #require(Self.phones.last)  // Jason's Pro Max
            #expect(s.top.screen == .hello && !s.setupDone, "Hello, not the login: \(s.top.screen)")
            #expect(Labels.setupWords(for: s.top, in: s)?.headline.contains("Spotify") != true, "no Spotify words")
            try renderPhone(s, phone, "never-asked-launch", time: 6)
            _ = reduce(&s, .select, env)  // the center asks for access
            _ = reduce(&s, .authDone(token: s.top.token, ok: true), env)  // Allow
            #expect(s.top.screen == .yourMusic, "Allow: Music, \(s.top.screen)")
            try savePhone(s, phone, "never-asked-allowed", time: 3)  // the first run's own look: no title bar check
        }
    }

    /// The phone drawn as `renderPhone` draws it, saved, with no check of the title bar.
    func savePhone(_ state: AppState, _ phone: Phone, _ name: String, time: Double) throws {
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.artwork, Artwork.none)
            .environment(\.animationTime, time)
            .frame(width: phone.size.width, height: phone.size.height)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = CGFloat(Snapshot.scale)
        let image = try #require(renderer.cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("phone-\(phone.name)-\(name).png"))
        }
    }
}
