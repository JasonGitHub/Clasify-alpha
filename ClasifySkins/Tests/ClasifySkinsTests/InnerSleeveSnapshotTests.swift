import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Skins 2 (#1170): the open album on the Duo's inner display, as a record sleeve: the cover on
/// the left page, the songs on the right. 3x pictures for the MATCH (`duo-inner-<what>.png`):
/// half way open, open, open with a song playing, songs loading, songs that cannot be read.
@Suite @MainActor struct InnerSleeveSnapshotTests {
    let shots = InnerAlbumScreenSnapshotTests()
    static func at(_ t: Double) -> Dependencies { Dependencies(now: { t }, random: { _ in 0 }) }
    static let mix = "p.mix"

    /// Album 4 in the middle with 12 songs, wide, its page open (as the reducer opens it).
    static func opened() -> AppState {
        var s = InnerAlbumScreenSnapshotTests.albums()
        let album = Album(id: "applemusic:album:4", name: "Album 4", artist: "Artist 4")
        let more = (1..<12).map { i in
            Track(id: "t4.\(i)", title: "Song \(i + 1)", artist: "a", duration: Double(150 + 13 * i), coverID: "c4", album: album)
        }
        s.library[0].tracks += more
        s.loadedTracks.insert(album.id)  // #1259: its songs were read before, so they show at once
        _ = reduce(&s, .screenShape(.wide), at(100))
        _ = reduce(&s, .flowTap(index: 4), at(100))  // to the middle
        _ = reduce(&s, .flowTap(index: 4), at(103))  // opens
        return s
    }

    /// A playlist with no songs read yet, in the middle and open: its page waits for them.
    static func waiting() -> AppState {
        var s = InnerAlbumScreenSnapshotTests.albums()
        s.library.append(Playlist(id: mix, name: "Road Mix", tracks: []))
        s.coverFlowShows = .all
        _ = reduce(&s, .screenShape(.wide), at(100))
        let i = s.coverFlowAlbums.firstIndex { $0.id == mix } ?? 0
        _ = reduce(&s, .flowTap(index: i), at(100))
        _ = reduce(&s, .flowTap(index: i), at(103))
        return s
    }

    func sum(_ c: (r: Int, g: Int, b: Int)) -> Int { c.r + c.g + c.b }

    @Test func theAlbumOpensLikeARecordSleeve() throws {
        let s = Self.opened(), m = InnerMeasures.duo
        #expect(s.inner.open && s.innerAlbum?.id == "applemusic:album:4")
        let cover = try shots.flat("c4")
        // Closed (fold 0) the sleeve's cover sits on the middle cover's place.
        let shut = try shots.render(s, place: 4, fold: 0, "open-0")
        #expect(shots.near(shots.rgb(shut, m.center, m.top + m.side / 2), cover), "the cover in the middle")
        _ = try shots.render(s, place: 4, fold: 0.5, "open-half")
        let open = try shots.render(s, place: 4, fold: 1, "open")
        // Open: the cover fills the left page; the song page lies right of the spine.
        let left = m.pagesLeft + m.pageSide / 2, top = m.pagesTop + m.pageSide / 2
        #expect(shots.near(shots.rgb(open, left, top), cover), "the cover on the left page")
        let bare = try shots.render(InnerAlbumScreenSnapshotTests.albums(0), place: 0, "open-none")
        let page = shots.rgb(open, m.spine + 300, m.pagesTop + 60), behind = shots.rgb(bare, m.spine + 300, m.pagesTop + 60)
        #expect(!shots.near(page, behind, 6), "no song page right of the spine: \(page)")
        // The page is as tall as the cover: 40 under both, the same shadowed background shows
        // (c8fea11 drew 12 rows past the page's foot, so the page showed there).
        let foot = m.pagesTop + m.pageSide + 40
        let under = shots.rgb(open, m.spine + 225, foot), underCover = shots.rgb(open, m.pagesLeft + 225, foot)
        #expect(shots.near(under, underCover, 12), "the song page reaches under the cover: \(under) over \(underCover)")
    }

    @Test func theOpenPageMarksThePlayingSong() throws {
        var s = Self.opened()
        _ = reduce(&s, .songTap(row: 3), Self.at(104))
        s.isPlaying = true
        #expect(s.current == TrackRef(playlist: "applemusic:album:4", track: s.tracks(in: "applemusic:album:4")[3].id))
        let m = InnerMeasures.duo
        let shot = try shots.render(s, place: 4, fold: 1, "open-playing")
        // Row 4 (the fourth, 44 high, 2 under the 92 header) is lit; row 3 is not.
        let x = m.spine + 16 + 3, rowTop = m.pagesTop + 92 + 2
        let lit = shots.rgb(shot, x, rowTop + 3 * 44 + 22), plain = shots.rgb(shot, x, rowTop + 2 * 44 + 22)
        #expect(sum(lit) > sum(plain) + 15, "the playing row is not lit: \(lit) over \(plain)")
    }

    /// Codex on #1211: with only the strip's small copy in memory (no full cover yet), the open
    /// sleeve shows that copy, not the empty cover.
    @Test func theSleeveShowsTheSmallCopyWhileTheCoverIsNotInMemory() throws {
        let s = Self.opened(), m = InnerMeasures.duo
        let copy = try #require(PocketSnapshotTests.flatCover("c4"))
        let art = Artwork({ _ in nil }, soft: { _ in copy })
        let open = try shots.render(s, place: 4, art: art, fold: 1, "open-small-copy")
        let shown = shots.rgb(open, m.pagesLeft + m.pageSide / 2, m.pagesTop + m.pageSide / 2)
        let cover = try shots.flat("c4")
        #expect(shots.near(shown, cover), "the small copy is not on the left page: \(shown)")
    }

    /// Codex on #1211: a song of album 4 that plays from another list (here a Liked list) opens
    /// album 4 (`innerPlayingAlbum`), so its row is lit there too.
    @Test func aSongPlayingFromAnotherListIsMarkedOnItsAlbumsPage() throws {
        var s = Self.opened()
        let song = s.tracks(in: "applemusic:album:4")[3]
        s.library.append(Playlist(id: "p.liked", name: "Liked", tracks: [song]))
        s.current = TrackRef(playlist: "p.liked", track: song.id)
        s.isPlaying = true
        let m = InnerMeasures.duo
        let shot = try shots.render(s, place: 4, fold: 1, "open-playing-elsewhere")
        let x = m.spine + 16 + 3, rowTop = m.pagesTop + 92 + 2
        let lit = shots.rgb(shot, x, rowTop + 3 * 44 + 22), plain = shots.rgb(shot, x, rowTop + 2 * 44 + 22)
        #expect(sum(lit) > sum(plain) + 15, "the playing row is not lit: \(lit) over \(plain)")
    }

    /// Codex on #1211: with Reduce Motion the wait's timeline does not run, so it must still be
    /// asked to draw once the shapes are due, or the page stays blank.
    @Test func withReduceMotionTheWaitStillShowsItsShapes() {
        let since = 1000.0
        #expect(InnerSongsWait.opacity(at: since + 0.1, since: since) == 0)
        let due = InnerSongsWait.reveal(since: since).map(\.timeIntervalSinceReferenceDate)
        #expect(due.contains { InnerSongsWait.opacity(at: $0, since: since) == 1 }, "no redraw when the shapes are due: \(due)")
    }

    @Test func aPageWaitsForItsSongsAndSaysWhenTheyCannotBeRead() throws {
        var s = Self.waiting()
        #expect(s.innerPage == .loading)
        let m = InnerMeasures.duo
        _ = try shots.render(s, place: Double(s.innerIndex), fold: 1, "songs-loading")
        let token = s.inner.songs?.token ?? -1
        _ = reduce(&s, .tracksLoaded(token: token, playlist: Self.mix, tracks: nil), Self.at(104))
        #expect(s.innerPage == .cantReach)
        let lost = try shots.render(s, place: Double(s.innerIndex), fold: 1, "songs-cant-load")
        // The words sit in the middle of the rows area, white on the page.
        let rows = m.pagesTop + 92, middle = m.spine + m.songPage / 2
        #expect(shots.brightest(lost, top: rows + 100, height: 80, center: middle) > 200, "no Can't Reach words")
    }
}
