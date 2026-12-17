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
        s.letterStripRules.map { strip in strip.slots.map { s.coverFlowAlbums[$0].name } }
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
        #expect(Features(.phone).coverFlowLetters && !Features(.mac).coverFlowLetters)  // PR B: the phone
    }

    @Test func noLetterNoLetterStrip() {
        var s = withCoverFlow(tenAlbums)
        send(&s, .select, now: 150)
        send(&s, .wheel(1), now: 151)
        #expect(s.letterStripRules == nil && s.coverFlowLetterStart == nil)
    }

    @Test func theStartingPlaceHoldsTheAlbumTheSpinIsOn() {
        let s = spunToAja()
        #expect(names(s) == ["1989", "Aja", "Blue", "Clouds", "Dark Side", "Eno", "Fame", "Gold"])
        #expect(s.letterStripRules?.place == 1)
    }

    @Test func aStepMovesOnePlaceAndThreePlacesAwayTheStartingPlaceTakesItsFirstAlbum() {
        var s = spunToAja()
        send(&s, .wheel(1), now: 200.4)
        #expect(s.letterStripRules?.place == 2 && names(s)?[1] == "Aja")
        send(&s, .wheel(1), now: 200.5)
        #expect(s.letterStripRules?.place == 3 && names(s)?[1] == "Aja")
        send(&s, .wheel(1), now: 200.6)  // Dark Side: three places from A
        #expect(s.letterStripRules?.place == 4 && names(s)?[1] == "Abbey Road")
        for t in [200.7, 200.8, 200.9] { send(&s, .wheel(-1), now: t) }
        #expect(s.letterStripRules?.place == 1 && s.coverFlowAlbums[s.top.sel].name == "Abbey Road")
        #expect(names(s)?[1] == "Abbey Road")  // as built, the landing album is A's first
    }

    @Test func comingBackSoonerTheStartingPlaceChangesWhenItIsTheTarget() {
        var s = spunToAja()
        send(&s, .wheel(1), now: 200.4)  // Blue
        #expect(names(s)?[1] == "Aja")
        send(&s, .wheel(-1), now: 200.5)  // back to A: its first album, Abbey Road (as built)
        #expect(s.letterStripRules?.place == 1 && s.coverFlowAlbums[s.top.sel].name == "Abbey Road")
        #expect(names(s)?[1] == "Abbey Road" && s.coverFlowLetterStart == nil)
    }

    @Test func aStartOnALettersFirstAlbumKeepsNoStartAlbum() {
        var s = withCoverFlow(tenAlbums)
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: "t3")  // Gold
        send(&s, .wheel(1), .select, now: 150)
        for i in 0..<6 { send(&s, .wheel(-1), now: 200 + Double(i) * 0.05) }  // to Blue, B's first
        #expect(s.coverFlowLetterStart == nil)
        #expect(names(s) == ["1989", "Abbey Road", "Blue", "Clouds", "Dark Side", "Eno", "Fame", "Gold"])
        #expect(s.letterStripRules?.place == 2)
    }

    @Test func theLetterStripEndsWithTheLetter() {
        // The tick after the letter's time.
        var s = spunToAja()
        send(&s, .tick, now: 202)
        #expect(s.coverFlowLetter == nil && s.letterStripRules == nil && s.coverFlowLetterStart == nil)
        // Select: the song panel.
        s = spunToAja()
        send(&s, .select, now: 200.4)
        #expect(s.letterStripRules == nil && s.coverFlowLetterStart == nil)
        // MENU: back to the main menu.
        s = spunToAja()
        send(&s, .menu, now: 200.4)
        #expect(s.letterStripRules == nil && s.coverFlowLetterStart == nil)
        // A finger on the phone's strip.
        s = spunToAja()
        s.platform = .phone
        send(&s, .flowDrag(travel: 0), now: 200.4)
        #expect(s.letterStripRules == nil && s.coverFlowLetterStart == nil)
    }

    @Test func aLibraryChangeKeepsTheStartAlbumByID() {
        var s = spunToAja()
        s.refreshing = [Playlist.likedSongsID]
        let left = s.library[0].tracks.filter { $0.id != "t1" }  // "1989" leaves: every index moves
        send(&s, .tracksRefreshed(playlist: Playlist.likedSongsID, tracks: left), now: 200.4)
        #expect(names(s) == ["Aja", "Blue", "Clouds", "Dark Side", "Eno", "Fame", "Gold"])
        #expect(s.letterStripRules?.place == 0)
    }

    /// The flag gates the strip: off (the Mac), the store gives none, and every other part of the
    /// state is what it was before this change. On the phone it gives the rules' strip.
    @Test func theFlagOffGivesNoStripAndChangesNothingElse() {
        var s = spunToAja()
        #expect(!s.features.coverFlowLetters && s.coverFlowLetterStrip == nil && s.letterStripRules != nil)
        #expect(Features(.phone).coverFlowLetters && !Features(.mac).coverFlowLetters && !Features(.macStore).coverFlowLetters)
        var phone = s
        phone.platform = .phone
        #expect(phone.coverFlowLetterStrip == s.letterStripRules)
        var withoutStart = s
        withoutStart.coverFlowLetterStart = nil
        s.coverFlowLetterStart = nil
        #expect(s == withoutStart)
        // The same steps with the start album never set give the same state (the field is the only change).
        var a = spunToAja(), b = spunToAja()
        send(&a, .wheel(1), .wheel(1), now: 200.5)
        send(&b, .wheel(1), .wheel(1), now: 200.5)
        a.coverFlowLetterStart = nil
        b.coverFlowLetterStart = nil
        #expect(a == b && a.top.sel == b.top.sel)
    }

    /// CTO: `letterJump` and `firsts` use the same letter rule. A walk from the first album to the
    /// last, one letter at a time, lands on every first in order, and on nothing else.
    @Test func aLetterWalkLandsOnEachFirstInOrder() {
        let names = ["1989", "2046", "Abba", "abbey", "Air", "Ä la carte", "Beck", "björk", "Cake", "Cher", "Ça va",
                     "Doves", "The Doors", "Eno", "Zero", "Zoo", "ÉPI", "Écho", "_x", "Ölé", "Ömer"]
        let albums = withCoverFlow(names).coverFlowAlbums
        let firsts = CoverFlowLetters.firsts(albums)
        var i = 0, landed = [0]
        while true {
            let next = AppState.letterJump(from: i, by: 1, in: albums)
            if next == i { break }
            landed.append(next)
            i = next
        }
        #expect(landed == firsts, "letter walk \(landed) vs firsts \(firsts)")
        // And back, from the last album: each step lands on a first, the first album at the end.
        var back: [Int] = []
        i = albums.count - 1
        while i > 0 {
            i = AppState.letterJump(from: i, by: -1, in: albums)
            back.append(i)
        }
        #expect(back.allSatisfy(firsts.contains) && back.last == 0)
        // Each letter is one run in the order (no letter comes twice), so a place is one letter.
        let letters = firsts.map { Album.letter(albums[$0].name) }
        #expect(Set(letters).count == letters.count, "a letter shows twice: \(letters)")
    }

    /// CTO: the cost of `firsts` (it walks the whole list) for 1,150 albums, as in Jason's library.
    @Test func firstsForAThousandAlbumsIsQuick() {
        let names = (0..<1150).map { i in String(UnicodeScalar(UInt8(65 + i % 26))) + " album \(i)" }
        let albums = withCoverFlow(names).coverFlowAlbums
        let clock = ContinuousClock()
        var firsts: [Int] = []
        let took = clock.measure { for _ in 0..<10 { firsts = CoverFlowLetters.firsts(albums) } }
        let each = took / 10
        print("CLA-308 part 2: firsts for \(albums.count) albums took \(each) (debug build, Linux CI)")
        #expect(firsts.count == 26)
        #expect(each < .milliseconds(50), "firsts took \(each)")
    }
}


/// CLA-308 part 2, CTO point 7: during a letter spin no cover on screen is drawn empty, in
/// flight and at the stop. On screen are the letter strip's covers within 7 places of its
/// drawn place (which lies between the last place and the new one), and, while it fades in or
/// out, the real strip's covers within 7 places of the middle. Every one of them must be a
/// cover the loader keeps (`ArtworkLoader.wantedCovers`: `coverFlowCovers` and
/// `coverFlowLetterCovers`). "Kept" stands for "drawn": a kept cover that has not come yet shows
/// its small copy (part 1).
@Suite struct CoverFlowLetterCoversTests {
    @Test func noCoverOnScreenIsOutsideTheKeptCoversDuringALetterSpin() {
        // 300 albums over 10 letters (30 each), each with its own small cover.
        let letters = ["A", "B", "C", "D", "E", "F", "G", "H", "I", "J"]
        var s = withCoverFlow((0..<300).map { letters[$0 / 30] + String(format: "%03d", $0) })
        s.library[0].tracks = s.library[0].tracks.enumerated().map { i, t in
            var t = t
            t.coverID = "c\(i)"
            return t
        }
        s.platform = .phone
        send(&s, .select, now: 150)
        s.top.sel = 40  // B, not the letter's first: the start album holds the place
        var lastPlace: Int?
        var checked = 0
        func check(_ s: AppState, _ when: String) {
            let kept = s.coverFlowCovers(large: false).union(s.coverFlowLetterCovers)
            let list = s.coverFlowAlbums
            func onScreen(_ k: Int) -> String? { s.albumCovers[list[k].id] }
            // The real strip (fading in or out, and at rest).
            let sel = s.top.sel
            for k in max(0, sel - 7)...min(list.count - 1, sel + 7) {
                #expect(onScreen(k).map(kept.contains) ?? true, "\(when): real strip cover \(k) not kept")
                checked += 1
            }
            guard let strip = s.coverFlowLetterStrip else { return }
            let from = min(lastPlace ?? strip.place, strip.place), to = max(lastPlace ?? strip.place, strip.place)
            for k in max(0, from - 7)...min(strip.slots.count - 1, to + 7) {
                #expect(onScreen(strip.slots[k]).map(kept.contains) ?? true, "\(when): letter strip slot \(k) not kept")
                checked += 1
            }
            lastPlace = strip.place
        }
        var t = 200.0
        for i in 0..<40 {  // fast steps forward one way: the letter shows (the phone: from the 15th, CLA-369)
            send(&s, .wheel(1), now: t)
            check(s, "forward step \(i)")
            t += 0.05
        }
        #expect(s.coverFlowLetterStrip != nil)
        for i in 0..<20 {  // and back
            send(&s, .wheel(-1), now: t)
            check(s, "back step \(i)")
            t += 0.05
        }
        send(&s, .tick, now: t + 5)  // the letter ends: the stop
        #expect(s.coverFlowLetterStrip == nil)
        check(s, "stop")
        #expect(checked > 600)
    }
}
