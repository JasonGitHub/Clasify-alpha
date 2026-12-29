import Testing
@testable import ClasifyCore

/// #1473, #1491: on the iPhone a fast wheel turn (two full circles in 1.6 s, one way) jumps by letter
/// in Artists, Albums and Songs. While the letter shows, each second step goes to the first item of
/// the next or previous letter. How the letter stays and ends: `LetterThumbTests`.
@Suite struct LetterListsTests {
    /// 2 numbers, "The Lamps" (L in Artists and Songs), then 8 names for each of A to L.
    static let names = ["1989", "24 Hours", "The Lamps"] + "ABCDEFGHIJKL".flatMap { c in (0..<8).map { "\(c)name \($0)" } }
    static let lists: [Screen] = [.artists, .albums, .tracks(playlist: Playlist.songsID), .tracks(playlist: Playlist.allSongsID)]

    /// The iPhone with the switch on and `screen` open, each of `names` an artist, an album and a song.
    func state(_ screen: Screen, _ names: [String] = names, on: Bool = true, platform: Platform = .phone) -> AppState {
        var s = AlbumsFromAllTests().state(allRead: false, platform: platform)
        s.letterListsOn = on
        fill(&s, names)
        s.stack.append(Frame(screen: screen))
        return s
    }
    func songs(_ names: [String]) -> [Track] {
        Track.titleOrder(names.map { n in
            Track(id: "applemusic:song:" + n, title: n, artist: n, duration: 100, album: Album(id: "applemusic:album:" + n, name: n, artist: n))
        })
    }
    func fill(_ s: inout AppState, _ names: [String]) {
        let songs = songs(names)
        s.library = [Playlist.libraryID, Playlist.songsID, Playlist.allSongsID, "applemusic:playlist:p"].map { Playlist(id: $0, name: "", tracks: songs) }
        for list in s.library { s.loadedTracks.insert(list.id); s.readAt[list.id] = 100 }
        s.artists = Playlist.byName(names.map { Playlist(id: "applemusic:artist:" + $0, name: $0, tracks: []) }, \.name)
        s.artistsLoaded = true; s.readAt[AppState.artistsKey] = 100
    }
    func name(_ s: AppState) -> String {
        let rows = s.rows(for: s.top)
        guard rows.indices.contains(s.top.sel) else { return "none" }
        return switch rows[s.top.sel] {
        case .artist(let id), .album(let id), .track(let id): id.split(separator: ":").last.map(String.init) ?? ""
        default: "?"
        }
    }
    func spin(_ s: inout AppState, _ count: Int, by d: Int = 1, from start: Double = 200, gap: Double = 0.05) {
        for i in 0..<count { send(&s, .wheel(d), now: start + Double(i) * gap) }
    }
    /// The letter shows, and the selection is on row `sel`.
    func lettered(_ screen: Screen, sel: Int = 20, _ names: [String] = names) -> AppState {
        var s = state(screen, names)
        spin(&s, 30, from: 199.5)
        #expect(s.listLetter != nil, "\(screen)")
        s.top.sel = sel; s.top.off = max(0, sel - 2)
        return s
    }

    // MARK: the trigger

    @Test func thirtyStepsIn1600MsShowTheLetter() {
        for screen in Self.lists {
            var s = state(screen)
            spin(&s, 29, gap: 1.6 / 29)
            #expect(s.listLetter == nil && s.top.sel > 0)
            var plain = state(screen, on: false)
            spin(&plain, 29, gap: 1.6 / 29)
            send(&s, .wheel(1), now: 201.6); send(&plain, .wheel(1), now: 201.6)
            #expect(s.listLetter == Album.letter(name(s)) && s.coverFlowLetter == nil)
            #expect(s.top == plain.top, "the step that ends the turn moves rows as today")
        }
    }

    @Test func aSlowerTurnOrATurnBackShowsNone() {
        var s = state(.artists)
        spin(&s, 60, gap: 1.7 / 29)
        #expect(s.listLetter == nil)
        s = state(.artists)
        spin(&s, 8, gap: 0.03)
        spin(&s, 29, by: -1, from: 200.24, gap: 0.03)
        #expect(s.listLetter == nil)
        send(&s, .wheel(-1), now: 201.11)
        #expect(s.listLetter != nil)
    }

    // MARK: the jumps

    @Test func eachSecondStepGoesToTheFirstItemOfALetterOnTheTopRow() {
        for screen in Self.lists {
            var s = lettered(screen)  // C or D
            let here = s.listLetter ?? ""
            var seen = [here]
            for i in 0..<4 {
                let before = s
                send(&s, .wheel(1), now: 201 + Double(i) * 0.1)
                #expect(s.top == before.top && s.listLetter == before.listLetter && !wheelMoved(from: before, to: s), "the silent step")
                send(&s, .wheel(1), now: 201.05 + Double(i) * 0.1)
                #expect(s.top.off == s.top.sel, "\(screen): on the top row")
                #expect(name(s).hasSuffix("name 0"))
                seen.append(s.listLetter ?? "")
            }
            let from = Character(here).asciiValue ?? 0
            #expect(seen == (0..<5).map { String(Character(UnicodeScalar(from + UInt8($0)))) })
            send(&s, .wheel(-1), .wheel(-1), now: 201.5)
            #expect(s.listLetter == seen[3] && name(s) == seen[3] + "name 0" && s.top.off == s.top.sel)
        }
    }

    @Test func theFirstAndLastLetterAndTheListsEnd() {
        for screen in Self.lists {
            var s = lettered(screen, sel: 5, Self.names + ["Zebra"])
            for _ in 0..<6 { send(&s, .wheel(-1), now: 201) }
            #expect(s.listLetter == "#" && s.top.sel == 0 && s.top.off == 0)
            for _ in 0..<40 { send(&s, .wheel(1), now: 201.2) }
            let last = s.top, rows = s.rows(for: s.top).count
            #expect(s.listLetter == "Z" && last.sel == rows - 1)
            #expect(last.off == rows - s.shownRows, "as high as the list allows")
            let before = s
            send(&s, .wheel(1), now: 201.3)
            #expect(s.top == last && !wheelMoved(from: before, to: s), "no click on the last item")
        }
    }

    /// The letter comes from the name that the list sorts by, so no letter comes back later.
    @Test func theLettersAreInTheListsOrder() {
        for screen in Self.lists {
            let s = state(screen, Self.names + ["The The", "the 1975", "Élan", "ábc", "The Beatles", "(What", "Ольга"])
            guard let list = s.letterList else { Issue.record("no letters on \(screen)"); continue }
            #expect(list.count == s.rows(for: s.top).count)
            let runs = (0..<list.count).map(list.letter).reduce(into: [String]()) { if $0.last != $1 { $0.append($1) } }
            #expect(runs.count == Set(runs).count && runs.first == "#" && runs.last == "О", "\(screen) \(runs)")
        }
        var s = lettered(.artists), a = lettered(.albums)
        s.top.sel = s.rows(for: s.top).firstIndex(of: .artist("applemusic:artist:The Lamps")) ?? -1
        a.top.sel = a.rows(for: a.top).firstIndex(of: .album("applemusic:album:The Lamps")) ?? -1
        #expect(s.listLetter == "L" && a.listLetter == "T", "Albums as Cover Flow")
    }

    // MARK: the end

    @Test func anotherScreenEndsIt() {
        for screen in Self.lists {
            for action in [Action.select, .menu, .holdHome] {
                var s = lettered(screen)
                send(&s, action, now: 201)
                #expect(s.top.screen != screen && s.letterUntil == 0 && s.coverFlowSteps.isEmpty, "\(screen) \(action)")
            }
        }
        var s = lettered(.artists)
        send(&s, .reset)
        #expect(s.letterUntil == 0 && s.letterListsOn)
        s.letterListsOn = false
        send(&s, .reset)
        #expect(!s.letterListsOn)
    }

    /// A quiet read lands under the letter: fewer rows, then none.
    @Test func aListThatShrinksUnderTheLetterStaysInRange() {
        var s = lettered(.artists, sel: 90), t = lettered(.tracks(playlist: Playlist.songsID), sel: 90), a = lettered(.albums, sel: 90)
        s.songsScope = .libraryOnly  // else Artists also shows the All list's artists
        for names in [Array(Self.names.prefix(12)), []] {
            s.refreshing.insert(AppState.artistsKey)
            send(&s, .artistsRefreshed(names.map { Playlist(id: "applemusic:artist:" + $0, name: $0, tracks: []) }), now: 201)
            t.refreshing.insert(Playlist.songsID)
            send(&t, .tracksRefreshed(playlist: Playlist.songsID, tracks: songs(names)), now: 201)
            for list in [Playlist.libraryID, Playlist.allSongsID] {
                a.refreshing.insert(list)
                send(&a, .tracksRefreshed(playlist: list, tracks: songs(names)), now: 201)
            }
            for var x in [s, t, a] {
                #expect(x.rows(for: x.top).count == names.count, "\(x.top.screen)")
                #expect(names.isEmpty == (x.listLetter == nil), "\(x.top.screen)")
                for d in [1, -1, -1, 1] {
                    send(&x, .wheel(d), .wheel(d), now: 201.1)
                    let rows = x.rows(for: x.top).count
                    #expect(names.isEmpty || (0..<rows).contains(x.top.sel) && (0...x.top.sel).contains(x.top.off))
                }
            }
        }
    }

    // MARK: everything else as today

    @Test func noOtherListTheMacAndTheSwitchOffMoveRows() {
        let others: [Screen] = [.main, .settings, .tracks(playlist: "applemusic:playlist:p"), .tracks(playlist: Playlist.likedSongsID),
                                .tracks(playlist: "applemusic:album:Aname 0"), .artistAlbums(artist: "applemusic:artist:Aname 0"), .search]
        for screen in others {
            var on = state(screen), off = state(screen, on: false)
            spin(&on, 40); spin(&off, 40)
            #expect(on.stack == off.stack && on.letterUntil == 0 && on.coverFlowSteps.isEmpty, "\(screen)")
        }
        for screen in Self.lists {
            var off = state(screen, on: false), mac = state(screen, platform: .mac)
            spin(&off, 40); spin(&mac, 40)
            var speed = WheelSpeed(), rows = 0
            for i in 0..<40 { rows = min(rows + speed.rows(at: 200 + Double(i) * 0.05), Self.names.count - 1) }
            #expect(off.top.sel == rows && mac.top.sel == rows && off.letterUntil == 0 && mac.letterUntil == 0)
        }
        #expect(!Features(.mac).letterLists && !Features(.macStore).letterLists && !Features(.phone).letterLists)  // off: CLA-414
    }

    /// The iPhone as it ships: a fast turn in Songs, past the letters' trigger and with the thumb's own
    /// marks, shows no letter box and moves rows by `WheelSpeed` only, there and back.
    @Test func aFastTurnInSongsMovesRowsOnly() {
        for screen in Self.lists {
            var s = state(screen, on: false)
            #expect(s.features == Features(.phone), "nothing is switched on for this test")
            var speed = WheelSpeed(), sel = 0, now = 200.0
            for (count, d) in [(60, 1), (45, -1)] {
                for i in 0..<count {
                    now += 0.02
                    send(&s, .wheel(d), .wheelThumb(.moved), now: now)
                    sel = clamp(sel + speed.rows(at: now) * d, 0, Self.names.count - 1)
                    #expect(s.top.sel == sel && s.listLetter == nil && s.letterUntil == 0 && !s.lettersFollowThumb, "\(screen) \(d) \(i)")
                }
            }
        }
    }

    // MARK: speed

    #if DEBUG
    /// 10,000 songs: a jump makes the letters from the selected row to its goal, not of every song.
    @Test func aJumpInTenThousandSongsReadsFewNames() {
        let many = (0..<10_000).map { "\(Character(UnicodeScalar(UInt8(65 + $0 % 26)))) song \($0)" }
        for d in [1, -1] {
            var s = lettered(.tracks(playlist: Playlist.songsID), sel: 5_000, many)
            let count = FoldCount(), sel = s.top.sel
            Album.SortKey.$folds.withValue(count) { _ = send(&s, .wheel(d), .wheel(d), now: 201) }
            #expect(s.top.sel != sel)
            #expect(count.value > 0 && count.value < 1_000, "\(count.value) names for step \(d)")
        }
    }
    #endif
}
