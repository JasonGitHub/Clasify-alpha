import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-402 (Codex on the first build's set): the album screen, drawn by the phone skin in place
/// of the phone body, takes the same Brightness dim (CLA-360) and Keep Screen On dark look
/// (CLA-226, `LockDim`) as the upright phone's screen. Pictures `phone-inner-<what>.png`.
@Suite @MainActor struct InnerDimTests {
    let host = InnerHostSnapshotTests()
    let shots = InnerAlbumScreenSnapshotTests()

    func middle(_ s: AppState, _ name: String) throws -> (r: Int, g: Int, b: Int) {
        let m = InnerMeasures.duo
        let shot = try host.render(s, InnerAlbumScreenSnapshotTests.duo, name)
        return shots.rgb(shot, m.center, m.top + m.side / 2)
    }

    @Test func theBrightnessSettingDimsTheAlbumScreen() throws {
        let lit = InnerHostSnapshotTests.wide()
        var dim = lit
        dim.brightness = 0  // the lowest step: 40 % (`screenDim`)
        #expect(dim.innerShows && dim.screenDim < 0.41)
        let a = try middle(lit, "lit"), b = try middle(dim, "dim")
        // Black at 60 % over the screen: each channel near 40 % of the lit one.
        for (x, y) in [(a.r, b.r), (a.g, b.g), (a.b, b.b)] {
            #expect(abs(Double(y) - Double(x) * dim.screenDim) <= 8, "lit \(a), dim \(b)")
        }
    }

    @Test func keepScreenOnsDarkLookCoversTheAlbumScreen() throws {
        let lit = InnerHostSnapshotTests.wide()
        var dark = lit
        dark.keepScreenOn = true
        dark.backlightDark = true
        let a = try middle(lit, "lit"), b = try middle(dark, "dark")
        let want = (Int(LockDim.table[a.r]), Int(LockDim.table[a.g]), Int(LockDim.table[a.b]))
        #expect(abs(b.r - want.0) <= 10 && abs(b.g - want.1) <= 10 && abs(b.b - want.2) <= 10,
                "dark \(b), want \(want) (lit \(a))")
    }
}
