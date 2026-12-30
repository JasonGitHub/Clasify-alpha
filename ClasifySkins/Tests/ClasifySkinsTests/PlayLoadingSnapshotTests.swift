import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-347 (Jason "ok" 22:48 JST 12-15): on the iPhone, Play or Shuffle Songs with the list not
/// read opens Now Playing at once in its empty form, and the song arrives in place. Real-size
/// pictures (1x and 2x) of the SE and the Pro Max, White and Blue, for Designer 2's MATCH, as
/// `phone-<phone>-cla347-<glass>-<state>[-1x].png` in `SNAPSHOT_DIR`, a frame list of the
/// arrival (`cla347-frames/`), and the overlay of the shapes on the real lines
/// (`cla347-overlay-<phone>-<glass>.txt`).
extension PocketSnapshotTests {
    static let helloList = "applemusic:playlist:hello"

    /// The phone library with a list whose lines all start with a letter or digit with a flat
    /// top on the capital height and a flat bottom on the baseline ("Hello", "Eno", "Hello Mix",
    /// "1 of 3", "1:19", "-2:01"), so the pixel check measures the capital box exactly.
    func helloState() -> AppState {
        var s = phoneLibrary()
        let album = Album(id: "applemusic:album:9", name: "Hello Mix", artist: "Eno")
        s.library.append(Playlist(id: Self.helloList, name: "Hello Mix", tracks: (0..<3).map { i in
            Track(id: "h\(i)", title: i == 0 ? "Hello" : "Hello \(i)", artist: "Eno", duration: 200, coverID: "c\(i)", album: album)
        }))
        s.loadedTracks.insert(Self.helloList)
        s.current = TrackRef(playlist: Self.helloList, track: "h0")
        s.isPlaying = true
        s.t = 79
        return s
    }

    /// The empty Now Playing over the main menu; `older`: an older song still plays under it.
    func emptyNow(older: Bool) -> AppState {
        var s = helloState()
        s.stack = [Frame(screen: .main), Frame(screen: .nowLoading(list: Self.helloList), loading: true)]
        if !older { s.current = nil; s.isPlaying = false }
        return s
    }

    /// The song filled it: Now Playing on the same place.
    func filledNow() -> AppState {
        var s = helloState()
        s.stack = [Frame(screen: .main), Frame(screen: .now)]
        return s
    }


    /// The pictures for the MATCH, and the pixel check: at 2x, on the SE and the Pro Max, White
    /// and Blue, each of the four line shapes and the two time shapes has its top and bottom
    /// within 1 pixel of its real line's capital letters' top and baseline (each edge taken
    /// where its row is half covered); no dark text pixel
    /// shows on the empty form (no "Loading…", no "0:00"); the older song's words do not show.

    /// The arrival, frame by frame (Pro Max, White, 2x): `cla347-frames/age-<ms>.png` at 0,
    /// 40, 80, 120, 160, 200, 240, 280 and 320 ms after the song came.
}

extension PocketSnapshotTests {
    /// CLA-347: on the iPhone every Now Playing draws inside `LoadClock`, also when no load ran.
    /// That must not change the built screen: in each state (playing, a long title while it
    /// scrolls, paused, the volume bar, scrubbing, the shuffle slider, the audio quality mark),
    /// the iPhone's Now Playing is pixel-equal to the built drawing (its cover part under its
    /// other part, the two parts Cover Flow's flight draws, which do not use `LoadClock`).
}
