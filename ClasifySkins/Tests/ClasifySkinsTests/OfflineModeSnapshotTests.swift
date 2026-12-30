import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-365 (Jason "ok approved, build this" 01:57 JST 12-18, spec offline-mode-build-spec.md;
/// empty Cover Flow and Playlists: Jason 👍 01:59 JST): the iPhone's Offline Mode look. The
/// airplane mark in the title bar while offline, the Settings row, the two toasts, and the
/// empty Cover Flow ("No Albums", full screen) and Playlists ("No Playlists", split) offline.
/// Pictures for Designer 2's MATCH: `phone-<phone>-cla365-<case>-<glass>-s<scale>.png`.
extension PocketSnapshotTests {
    /// The phone's library, offline by the setting, with only Aja's song downloaded.
    func offlinePhone(_ stack: [Screen], playing: Bool = true) -> AppState {
        var s = phoneLibrary()
        s.stack = stack.map { Frame(screen: $0) }
        s.offlineSetting = true
        if !playing { s.current = nil; s.isPlaying = false }
        return s
    }

    /// Offline with no downloaded music: the setting on and a downloaded read that found
    /// nothing (with an unknown set the lists show everything, Favorite Songs too).
    func offlineEmpty(_ stack: [Screen]) -> AppState {
        var s = emptyPhone(stack)
        s.offlineSetting = true
        _ = reduce(&s, .downloadedRead(DownloadedSet(songs: [])), Dependencies(now: { 100 }, random: { _ in 0 }))
        return s
    }


    /// The mark's box as the mock fits it: the glyph's tight box (x 0 to 8.88) plus 0.5 unit each
    /// side, 1.25 pt a unit wide, 11 pt high; the glyph's ink inside it at the play mark's scale.

    /// The airplane shows only while offline, and only on the phone.

    /// Designer 2's MATCH (spec "Proof"): Pro Max and SE, White and Blue, 3x, 2x and 1x.
}
