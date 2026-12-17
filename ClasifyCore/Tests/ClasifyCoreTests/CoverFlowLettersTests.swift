import Testing
@testable import ClasifyCore

/// CLA-308 part 2 (spec fast-spin, mock 2 A): while the big letter shows, the strip holds one
/// cover per letter: the first album of each letter, and at the starting place the album the
/// spin started on (`AppState.coverFlowLetterStrip`).
///
/// `tenAlbums` in A-to-Z order: 0 "1989" (#), 1 "Abbey Road", 2 "Aja" (A), 3 "Blue", 4 "Born" (B),
/// 5 "Clouds" (C), 6 "Dark Side" (D), 7 "Eno" (E), 8 "Fame" (F), 9 "Gold" (G).
@Suite struct CoverFlowLettersTests {
    func names(_ s: AppState) -> [String]? {
        s.coverFlowLetterStrip.map { strip in strip.slots.map { s.coverFlowAlbums[$0].name } }
    }

    /// Cover Flow on Fame, then six fast steps back: one album each, the sixth (on Aja, inside
    /// the letter A) shows the letter.
    func spunToAja(at t: Double = 200) -> AppState {
        var s = withCoverFlow(tenAlbums)
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: "t8")  // Fame
        send(&s, .wheel(1), .select, now: 150)
        for i in 0..<6 { send(&s, .wheel(-1), now: t + Double(i) * 0.05) }
        #expect(s.coverFlowLetter == "A" && s.coverFlowAlbums[s.top.sel].name == "Aja")
        return s
    }

    @Test func theFirstsAndPlacesFollowTheLetters() {
        let albums = withCoverFlow(tenAlbums).coverFlowAlbums
        #expect(CoverFlowLetters.firsts(albums) == [0, 1, 3, 5, 6, 7, 8, 9])
        #expect((0..<10).map { CoverFlowLetters.place(of: $0, in: albums) } == [0, 1, 1, 2, 2, 3, 4, 5, 6, 7])
        #expect(CoverFlowLetters.firsts([]) == [])
        #expect(!Features(.phone).coverFlowLetters && !Features(.mac).coverFlowLetters)  // PR A: off
    }

    @Test func noLetterNoLetterStrip() {
        var s = withCoverFlow(tenAlbums)
        send(&s, .select, now: 150)
        send(&s, .wheel(1), now: 151)
        #expect(s.coverFlowLetterStrip == nil && s.coverFlowLetterStart == nil)
    }

    @Test func theStartingPlaceHoldsTheAlbumTheSpinIsOn() {
        let s = spunToAja()
        #expect(names(s) == ["1989", "Aja", "Blue", "Clouds", "Dark Side", "Eno", "Fame", "Gold"])
        #expect(s.coverFlowLetterStrip?.place == 1)
    }

    @Test func aStepMovesOnePlaceAndThreePlacesAwayTheStartingPlaceTakesItsFirstAlbum() {
        var s = spunToAja()
        send(&s, .wheel(1), now: 200.4)
        #expect(s.coverFlowLetterStrip?.place == 2 && names(s)?[1] == "Aja")
        send(&s, .wheel(1), now: 200.5)
        #expect(s.coverFlowLetterStrip?.place == 3 && names(s)?[1] == "Aja")
        send(&s, .wheel(1), now: 200.6)  // Dark Side: three places from A
        #expect(s.coverFlowLetterStrip?.place == 4 && names(s)?[1] == "Abbey Road")
        for t in [200.7, 200.8, 200.9] { send(&s, .wheel(-1), now: t) }
        #expect(s.coverFlowLetterStrip?.place == 1 && s.coverFlowAlbums[s.top.sel].name == "Abbey Road")
        #expect(names(s)?[1] == "Abbey Road")  // as built, the landing album is A's first
    }

    @Test func comingBackSoonerTheStartingPlaceChangesWhenItIsTheTarget() {
        var s = spunToAja()
        send(&s, .wheel(1), now: 200.4)  // Blue
        #expect(names(s)?[1] == "Aja")
        send(&s, .wheel(-1), now: 200.5)  // back to A: its first album, Abbey Road (as built)
        #expect(s.coverFlowLetterStrip?.place == 1 && s.coverFlowAlbums[s.top.sel].name == "Abbey Road")
        #expect(names(s)?[1] == "Abbey Road" && s.coverFlowLetterStart == nil)
    }

    @Test func aStartOnALettersFirstAlbumKeepsNoStartAlbum() {
        var s = withCoverFlow(tenAlbums)
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: "t3")  // Gold
        send(&s, .wheel(1), .select, now: 150)
        for i in 0..<6 { send(&s, .wheel(-1), now: 200 + Double(i) * 0.05) }  // to Blue, B's first
        #expect(s.coverFlowLetterStart == nil)
        #expect(names(s) == ["1989", "Abbey Road", "Blue", "Clouds", "Dark Side", "Eno", "Fame", "Gold"])
        #expect(s.coverFlowLetterStrip?.place == 2)
    }

    @Test func theLetterStripEndsWithTheLetter() {
        // The tick after the letter's time.
        var s = spunToAja()
        send(&s, .tick, now: 202)
        #expect(s.coverFlowLetter == nil && s.coverFlowLetterStrip == nil && s.coverFlowLetterStart == nil)
        // Select: the song panel.
        s = spunToAja()
        send(&s, .select, now: 200.4)
        #expect(s.coverFlowLetterStrip == nil && s.coverFlowLetterStart == nil)
        // MENU: back to the main menu.
        s = spunToAja()
        send(&s, .menu, now: 200.4)
        #expect(s.coverFlowLetterStrip == nil && s.coverFlowLetterStart == nil)
        // A finger on the phone's strip.
        s = spunToAja()
        s.platform = .phone
        send(&s, .flowDrag(travel: 0), now: 200.4)
        #expect(s.coverFlowLetterStrip == nil && s.coverFlowLetterStart == nil)
    }

    @Test func aLibraryChangeKeepsTheStartAlbumByID() {
        var s = spunToAja()
        s.refreshing = [Playlist.likedSongsID]
        let left = s.library[0].tracks.filter { $0.id != "t1" }  // "1989" leaves: every index moves
        send(&s, .tracksRefreshed(playlist: Playlist.likedSongsID, tracks: left), now: 200.4)
        #expect(names(s) == ["Aja", "Blue", "Clouds", "Dark Side", "Eno", "Fame", "Gold"])
        #expect(s.coverFlowLetterStrip?.place == 0)
    }
}
