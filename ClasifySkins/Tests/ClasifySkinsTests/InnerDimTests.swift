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

    /// The middle cover's pixel: the saved sRGB bytes (`srgb` true, which the dark look's formula
    /// maps; `rgb` reads them through `NSColor`, higher, CI on 41989bb: 146 as 161) or
    /// in the picture's own color space, where the dim's black is blended (Codex on #1223, as
    /// `BrightnessSnapshotTests.own`).
    func middle(_ s: AppState, _ name: String, srgb: Bool = true) throws -> (r: Int, g: Int, b: Int) {
        let m = InnerMeasures.duo
        let shot = try host.render(s, InnerAlbumScreenSnapshotTests.duo, name)
        if srgb { return shots.raw(shot, m.center, m.top + m.side / 2) }
        let k = Double(InnerAlbumScreenSnapshotTests.scale)
        let c = shot.colorAt(x: Int(m.center * k), y: Int((m.top + m.side / 2) * k)) ?? .clear
        return (Int((c.redComponent * 255).rounded()), Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded()))
    }



    /// Codex on #1223: the dark copy draws the same background picture as the lit screen (the
    /// skin's `InnerBackdropCache`, shared), through the dark look's formula.

    /// Codex on #1223: the dark copy draws the open album's song rows (it has no scroll view)
    /// at the live list's scroll (`InnerBackdropCache.songTops`). Drawn as the copy draws it
    /// (`pocketSnapshot`), with no live list beside it, which would write its own place.
}
