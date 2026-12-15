import AppKit
import ClasifyCore
import SwiftUI
import Testing
@testable import ClasifySkins

/// Paid flow: the pay screen's steps (pay screen 2b). The PNGs go to `SNAPSHOT_DIR` as `pocket-pay-*`.
@Suite(.timed) @MainActor struct PocketPayTests {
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

    /// Pay screen D1 (Jason "D1 for all" 13:34 JST 12-08): the song's cover, the default album
    /// art (no song), the refund line; then the wait, the failed page and "It's yours.". On the
    /// classic and on the black nano. PNGs `pocket-pay-d1-*` and `body-nano-pay-d1-*`.
    func cases() -> [(String, AppState)] {
        var song = pay(.join); song.payTrack = self.song()
        var rejoin = pay(.join); rejoin.freeSongs = ["a", "locked.1", "locked.2"]
        var waiting = pay(.waiting); waiting.payTrack = self.song()
        var failed = pay(.failed); failed.payTrack = self.song()
        return [("song", song), ("default", pay(.join)), ("rejoin", rejoin), ("waiting", waiting), ("failed", failed), ("joined", pay(.joined))]
    }

    /// One square: the cover when it is in memory; no song, no cover, or a cover that still
    /// loads: the default album art. "Keep listening." in every case.
    @Test func theSquareIsTheCoverOrTheDefaultArt() {
        #expect(PocketPay.cover(song(), art) === PocketPayTests.cover)
        #expect(PocketPay.cover(song(cover: false), art) == nil)
        #expect(PocketPay.cover(nil, art) == nil)
        #expect(PocketPay.cover(song(), Artwork({ _ in nil }, pending: { _ in true })) == nil)
    }

    @Test func thePayScreenD1() throws {
        let pill = top + 171 + 20, hint = (top + 225 - 18)...(top + 225 - 9)
        let gray = { (r: Int, g: Int, b: Int) in (130...175).contains(r) && b >= r && b - r < 40 }
        let dark = { (r: Int, g: Int, b: Int) in max(r, g, b) < 40 }
        let orange = { (r: Int, g: Int, b: Int) in r > 180 && g > 90 && b < 80 }
        let placeholder = { (r: Int, g: Int, b: Int) in r > 150 && b > r }
        // The square's middle: x 110 to 190, y 50 to 66 under the title bar (the band's rows).
        let square = (PocketSnapshotTests.screenLeft + 110)...(PocketSnapshotTests.screenLeft + 190), band = (top + 19 + 50)...(top + 19 + 66)
        for (name, s) in cases() {
            let shot = try shots.render(s, "pay-d1-\(name)", artwork: art, time: 103)
            #expect(any(shot, y: (top + 22)...(top + 25), x: (x - 145)...(x - 135), dark), "\(name): the stage")
            switch s.payStep {
            case .join:
                #expect(shot.isBlue(x, pill), "\(name): the pill")
                #expect(any(shot, y: hint, gray), "\(name): the hint")
            case .waiting:
                #expect(!shot.isBlue(x, pill) && any(shot, y: (top + 171 + 6)...(top + 171 + 19), gray), "the wait")
            case .failed:
                #expect(shot.isBlue(x, pill) && any(shot, y: (top + 225 - 16)...(top + 225 - 6), gray), "failed")
            case .joined:
                #expect(any(shot, y: (top + 90)...(top + 130)) { r, g, b in g > r + 60 && g > b + 40 } && !shot.isBlue(x, pill), "joined")
            }
            if s.payStep != .joined {
                #expect(any(shot, y: band, x: square, s.payTrack == nil ? placeholder : orange), "\(name): the square")
            }
            var nano = s
            nano.bodyOn = true; nano.body = .nano; nano.nanoColor = .black
            let skin = PocketSkin(state: nano, interactive: false).environment(\.artwork, art).environment(\.animationTime, 103)
            let renderer = ImageRenderer(content: skin)
            renderer.scale = 2
            let image = try #require(renderer.cgImage)
            K3DNanoMatchTests().save(K3DNanoMatchTests.bgra(image), image.width, image.height, "body-nano-pay-d1-\(name)")
        }
    }

    @Test func thePayWords() {
        var s = pay(.join)
        #expect(Labels.payWords(s) == .init(line: "Keep listening.", pill: "Join myPod", hint: "One payment. Yours to keep."))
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

    /// The Mac App Store version: "Already bought it? Restore" in the hint's place; one wheel
    /// turn selects it (white, bold). Apple's sheet does the purchase. PLACEHOLDER look until
    /// Jason OKs Designer 2's mock (section E). PNGs `pocket-pay-store-*`.
    @Test func theStorePayScreen() throws {
        func store(_ step: PayStep, sel: Int = 0) -> AppState {
            var s = sampleState(platform: .macStore)
            s.activated = false
            s.stack = [Frame(screen: .main), Frame(screen: .pay)]
            s.top.sel = sel
            s.payStep = step; s.payOpenedAt = 100; s.payTrack = song()
            return s
        }
        let line = (top + 225 - 18)...(top + 225 - 6)
        let gray = { (r: Int, g: Int, b: Int) in (130...175).contains(r) && b >= r && b - r < 40 }
        let white = { (r: Int, g: Int, b: Int) in min(r, g, b) > 225 }
        let join = try shots.render(store(.join), "pay-store-join", artwork: art, time: 103)
        #expect(join.isBlue(x, top + 171 + 20) && any(join, y: line, gray) && !any(join, y: line, white))
        let restore = try shots.render(store(.join, sel: AppState.payRestoreRow), "pay-store-restore", artwork: art, time: 103)
        #expect(any(restore, y: line, white) && !restore.isBlue(x, top + 171 + 20))  // mock E2: Join is outlined
        let failed = try shots.render(store(.failed), "pay-store-failed", artwork: art, time: 103)
        #expect(failed.isBlue(x, top + 171 + 20) && any(failed, y: line, gray))
        var missed = store(.failed)
        missed.payNotFound = true
        _ = try shots.render(missed, "pay-store-not-found", artwork: art, time: 103)
        #expect(Labels.payWords(missed).line == "We couldn’t find a purchase.")
        _ = try shots.render(store(.waiting), "pay-store-waiting", artwork: art, time: 103)
        #expect(Labels.payWords(store(.join)) == .init(line: "Keep listening.", pill: "Join myPod", hint: "Already bought it? Restore"))
        #expect(Labels.payWords(store(.waiting)) == .init(line: "Finish in the Apple window.", under: "Waiting for you"))
        #expect(Labels.payWords(store(.failed)).foot.isEmpty && Labels.payWords(store(.failed)).line == "That didn’t work. Try again?")
        #expect(Labels.payWords(store(.joined)).line == "It’s yours.")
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
