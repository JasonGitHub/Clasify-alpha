import AppKit
import ClasifyCore
import CoreGraphics
import CryptoKit
import SwiftUI
import Testing

@testable import ClasifySkins

/// A signed-in state with two playlists and Liked Songs. `platform`: the Mac App Store version's tests.
func sampleState(platform: Platform = .mac) -> AppState {
    var s = AppState(platform: platform)
    s.deviceColor = .silver
    s.signedIn = true
    s.stack = [Frame(screen: .main)]
    s.library = [
        Playlist(id: Playlist.likedSongsID, name: "Liked Songs", tracks: [
            Track(id: "spotify:track:1", title: "Paper Planes", artist: "M.I.A.", duration: 205),
            Track(id: "spotify:track:2", title: "Hey Ya!", artist: "OutKast", duration: 235,
                  coverID: String(repeating: "ab", count: 20)),
        ]),
        Playlist(id: "spotify:playlist:a", name: "Road Trip", tracks: (1...12).map {
            Track(id: "spotify:track:r\($0)", title: "Song \($0)", artist: "Band \($0)", duration: 180)
        }),
        Playlist(id: "spotify:playlist:b", name: "Empty", tracks: []),
    ]
    return s
}

@Suite struct LabelsTests {

    /// Card BN: Apple Music's library rows, lists and empty messages.

    /// CLA-103: the liked list's row and title use the name that the `Library` gives.

    /// Card BM (CLA-103): the Service row shows the value of the last press, and the texts
    /// that name the service follow the active library.

    /// The iPhone's app is Settings (#1269) and its screen is a message with a button (CLA-407);
    /// the Mac keeps System Settings, its rows and the small device.

    /// Card BM: the titles, rows and words of Pick Your Music, Access is off and Not subscribed.

    /// Card BW, 319 to 327: the words, the small device's mark and its cable on each Activate screen.

    /// Card BI v2: the beta screens' words (233, 234), the tag (279) and About's version (235).

    /// The launch build's update notice (Jason OK 17:27 JST 12-07, words-v1): the beta notice's look
    /// with its own words, no "beta" anywhere and no version number (Designer 2, 12-07).

    /// Round 13 setup: the titles, the color rows, and the words that show until each screen is drawn.

    /// Card AX: each login screen has its own headline, and only the first has the footnote.










}

@Suite @MainActor struct InputTests {

    /// CLA-97: the input count goes with its step and never clicks; the step itself still does.

    /// CLA-306 (Jason 11:16 and 12:08 JST 12-15): the Cover Flow finger's moves make no click
    /// sound; the click and tap per cover come from the store (`onFlowTick`). A tap on a cover
    /// is a press and clicks.

    /// #1228 (Jason 15:40 JST 12-23: a clicking sound when a swipe closes the album on a phone on
    /// its side): the page's finger moves and its lift make no click sound, as the Cover Flow
    /// finger's (CLA-306). The album screen's presses click: a tap beside the page, a song row,
    /// the bar's keys.

    /// #1283 (Jason 04:14 JST 12-24, build 179: dragging the bar's progress line clicks): the
    /// line's finger moves, its lift and its cancel make no click sound, as the page swipe's
    /// (#1228). A tap on the line with no move is a tap on the bar's song: a press, it clicks.

    /// CLA-183, card CS: on Search, the keys type; ←/→, S, R and Space are no shortcuts there.



    /// CLA-79: keys for the device window, or for no window while the device is in front.





    /// Pin the full WAV, including gain, sample rate and encoding, to the synthetic render.

    /// CLA-121: a click that waited for the sound output more than 100 ms is dropped, so no burst
    /// of late clicks plays after the first one.

    /// CLA-121: asking for a click returns at once. The sound plays on the click queue.


    /// Round 8 card AA: each long Now Playing line waits 1.5 s, scrolls once, then all rest 8 s.
    /// The title goes first, then the artist; a line that fits never takes a turn.

    /// CLA-141, card BF.2: the Status row (360) and Activation's row (361, 362).

    /// CLA-220: a playlist in Cover Flow says "Playlist" under its name and in its song panel;
    /// an album keeps its artist. The word is a label, not data other screens read.
}
