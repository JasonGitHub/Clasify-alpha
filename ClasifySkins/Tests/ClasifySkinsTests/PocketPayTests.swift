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



    /// The Mac App Store version: "Already bought it? Restore" in the hint's place; one wheel
    /// turn selects it (white, bold). Apple's sheet does the purchase. PLACEHOLDER look until
    /// Jason OKs Designer 2's mock (section E). PNGs `pocket-pay-store-*`.

    /// Settings in a launch build: the last row is "Sign in" (not joined) or "Sign out" (joined),
    /// and Sign out asks first. The PNGs: `pocket-settings-sign-in`, `-sign-out`, `-confirm-sign-out`.
}
