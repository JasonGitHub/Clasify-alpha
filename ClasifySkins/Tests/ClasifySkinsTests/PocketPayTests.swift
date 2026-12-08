import AppKit
import ClasifyCore
import SwiftUI
import Testing
@testable import ClasifySkins

/// Paid flow: the pay screen's steps (pay screen 2b). The PNGs go to `SNAPSHOT_DIR` as `pocket-pay-*`.
@Suite @MainActor struct PocketPayTests {
    let shots = PocketSnapshotTests()
    let x = PocketSnapshotTests.screenLeft + 150  // the screen's middle
    let top = PocketSnapshotTests.screenTop

    func pay(_ step: PayStep) -> AppState {
        var s = sampleState()
        s.beta = BetaBuild(signed: 0, launch: true)
        s.stack = [Frame(screen: .main), Frame(screen: .pay)]
        s.payStep = step
        s.payOpenedAt = 100
        return s
    }

    func any(_ shot: PocketSnapshotTests.Snapshot, y: ClosedRange<Int>, x: ClosedRange<Int>? = nil, _ test: (Int, Int, Int) -> Bool) -> Bool {
        let xs = x ?? (self.x - 60)...(self.x + 60)
        return y.contains { py in xs.contains { px in let c = shot.rgb(px, py); return test(c.r, c.g, c.b) } }
    }

    /// Pay screen 2b: a song that waits, with a cover ("c1") or none.
    func song(cover: Bool = true) -> Track {
        Track(id: "t1", title: "Time", artist: "Pink Floyd", duration: 413, coverID: cover ? "c1" : nil,
              album: Album(id: "a1", name: "The Dark Side of the Moon"))
    }

    /// A test cover: a dark square with a bright band, so the snapshot shows where it is.
    static let cover: CGImage = {
        let c = CGContext(data: nil, width: 200, height: 200, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(CGColor(red: 0.02, green: 0.02, blue: 0.03, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 200, height: 200))
        c.setFillColor(CGColor(red: 0.95, green: 0.55, blue: 0.1, alpha: 1)); c.fill(CGRect(x: 0, y: 90, width: 200, height: 20))
        return c.makeImage()!
    }()
    let art = Artwork { $0 == "c1" ? PocketPayTests.cover : nil }

    /// The 2 screens of spec 2b section D (C1 up next, F the box) and the refund line over each,
    /// on the classic and on the black nano. PNGs `pocket-pay-2b-*` and `body-nano-pay-2b-*`.
    func cases() -> [(String, AppState)] {
        var next = pay(.join); next.payTrack = song()
        let noSong = pay(.join)
        var rejoin = pay(.join); rejoin.freeSongs = ["a", "locked.1", "locked.2"]
        var rejoinSong = rejoin; rejoinSong.payTrack = song()
        return [("C1-next", next), ("F-nosong", noSong), ("rejoin-box", rejoin), ("rejoin-song", rejoinSong)]
    }

    /// Jason 12:57 JST 12-08: only whole screens. A song with its cover in memory shows; no
    /// song, no cover, or a cover that still loads: the box, with "Make it yours.".
    @Test func onlyASongWithItsCoverShows() {
        #expect(PocketPay.shown(song(), art)?.id == "t1")
        #expect(PocketPay.shown(song(cover: false), art) == nil)
        #expect(PocketPay.shown(nil, art) == nil)
        let loading = Artwork({ _ in nil }, pending: { _ in true })
        #expect(PocketPay.shown(song(), loading) == nil)
        var s = pay(.join); s.payTrack = song()
        #expect(Labels.payWords(s, song: false).line == "Make it yours." && Labels.payWords(s, song: true).line == "Keep listening.")
    }

    @Test func thePayScreen2b() throws {
        let pill = top + 171 + 20, hint = (top + 225 - 18)...(top + 225 - 9)
        let gray = { (r: Int, g: Int, b: Int) in (130...175).contains(r) && b >= r && b - r < 40 }
        let dark = { (r: Int, g: Int, b: Int) in max(r, g, b) < 40 }
        let cover = (PocketSnapshotTests.screenLeft + 40)...(PocketSnapshotTests.screenLeft + 110)
        for (name, s) in cases() {
            let shot = try shots.render(s, "pay-2b-\(name)", artwork: art, time: 103)
            #expect(shot.isBlue(x, pill), "\(name): the pill")
            #expect(any(shot, y: (top + 22)...(top + 25), x: (x - 145)...(x - 135), dark), "\(name): the stage")
            #expect(any(shot, y: hint, gray), "\(name): the hint")
            if s.payTrack != nil {
                // The cover's orange band at x 26 to 126 of the screen.
                let orange = { (r: Int, g: Int, b: Int) in r > 180 && g > 90 && b < 80 }
                #expect(any(shot, y: (top + 19 + 40)...(top + 19 + 80), x: cover, orange), "\(name): the cover")
            }
            var nano = s
            nano.bodyOn = true; nano.body = .nano; nano.nanoColor = .black
            let skin = PocketSkin(state: nano, interactive: false).environment(\.artwork, art).environment(\.animationTime, 103)
            let renderer = ImageRenderer(content: skin)
            renderer.scale = 2
            let image = try #require(renderer.cgImage)
            K3DNanoMatchTests().save(K3DNanoMatchTests.bgra(image), image.width, image.height, "body-nano-pay-2b-\(name)")
        }
        // The other steps on the stage: the wait (no pill, the gray spinner and words), It's
        // yours (the green circle), the failed page (the pill and the gray error line).
        var waiting = pay(.waiting); waiting.payTrack = song()
        let wait = try shots.render(waiting, "pay-2b-waiting", artwork: art, time: 103)
        #expect(!wait.isBlue(x, pill) && any(wait, y: (top + 171 + 6)...(top + 171 + 19), gray))
        let joined = try shots.render(pay(.joined), "pay-2b-joined", time: 103)
        #expect(any(joined, y: (top + 90)...(top + 130)) { r, g, b in g > r + 60 && g > b + 40 })
        #expect(!joined.isBlue(x, pill))
        var failing = pay(.failed); failing.payTrack = song()
        let failed = try shots.render(failing, "pay-2b-failed", artwork: art, time: 103)
        #expect(failed.isBlue(x, pill) && any(failed, y: (top + 225 - 16)...(top + 225 - 6), gray))
        _ = try shots.render(pay(.waiting), "pay-2b-waiting-box", time: 103)
    }

    @Test func thePayWords() {
        var s = pay(.join)
        #expect(Labels.payWords(s) == .init(line: "Make it yours.", pill: "Join myPod", hint: "One payment. Yours to keep."))
        s.payTrack = song()
        #expect(Labels.payWords(s) == .init(line: "Keep listening.", pill: "Join myPod", hint: "One payment. Yours to keep."))
        s.payStep = .waiting
        #expect(Labels.payWords(s) == .init(line: "Finish in your browser.", under: "Waiting for you", foot: "Cancel"))
        s.payStep = .joined
        #expect(Labels.payWords(s).line == "It’s yours." && Labels.payWords(s).under == "Thanks for joining us.")
        s.payStep = .failed
        #expect(Labels.payWords(s).foot == "That didn’t work. Please try again in a moment." && Labels.payWords(s).pill == "Join myPod")
        #expect(Labels.message(for: Frame(screen: .pay), in: s) == nil && Labels.title(.pay, in: s) == "myPod")
        // A refund lock keeps the built words (CTO 12-08): the line, "Join myPod", the center hint.
        s.payStep = .join
        s.freeSongs = ["a", "locked.1", "locked.2"]
        #expect(Labels.payWords(s) == .init(line: "Join myPod again to keep listening.", pill: "Join myPod", hint: "Press center button to join"))
        s.payStep = .failed
        #expect(Labels.payWords(s).line == "Join myPod again to keep listening.")
    }

    /// Settings in a launch build: the last row is "Sign in" (not joined) or "Sign out" (joined),
    /// and Sign out asks first. The PNGs: `pocket-settings-sign-in`, `-sign-out`, `-confirm-sign-out`.
    @Test func settingsSignInAndSignOut() throws {
        var s = sampleState()
        s.beta = BetaBuild(signed: 0, launch: true)
        s.stack = [Frame(screen: .main), Frame(screen: .settings)]
        s.activated = false
        s.top.sel = s.rows(for: s.top).count - 1
        s.scrollUntil = 1
        #expect(s.rows(for: s.top).last == .signIn && Labels.row(.signIn, on: .settings, in: s).label == "Sign in")
        let signIn = try shots.render(s, "settings-sign-in")
        #expect(signIn.isBlue(100, PocketSnapshotTests.rowCenter(s.top.sel)))
        s.activated = true
        #expect(s.rows(for: s.top).last == .signOut && Labels.row(.signOut, on: .settings, in: s).label == "Sign out")
        let signOut = try shots.render(s, "settings-sign-out")
        #expect(signOut.isBlue(100, PocketSnapshotTests.rowCenter(s.top.sel)))
        s.stack.append(Frame(screen: .confirm))
        #expect(s.rows(for: s.top) == [.cancel, .confirmSignOut] && Labels.title(.confirm, in: s) == "Sign out?")
        #expect(Labels.row(.confirmSignOut, on: .confirm, in: s).label == "Sign out")
        let confirm = try shots.render(s, "confirm-sign-out")
        #expect(confirm.isBlue(100, PocketSnapshotTests.rowCenter(0)))  // Cancel first
    }
}
