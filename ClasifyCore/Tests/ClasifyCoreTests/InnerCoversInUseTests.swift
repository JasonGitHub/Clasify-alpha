import Testing
@testable import ClasifyCore

/// CLA-402: the album screen's covers are in use, so the phone's loader loads them (the first
/// build's walk: "asks with no load: 22 (cover flow album 22; top main (half))", and the middle
/// cover, the background and the page waited for a song to play).
@Suite struct InnerCoversInUseTests {
    /// The phone held wide on the main menu, twenty albums: album `i` has the small cover "s<i>"
    /// and the large cover "L<i>".
    static func wide() -> AppState {
        var s = InnerAlbumsTests.apple((0..<20).map { "Album " + ($0 < 10 ? "0" : "") + "\($0)" })
        s.library[0].tracks = s.library[0].tracks.enumerated().map { i, t in
            Track(id: t.id, title: t.title, artist: t.artist, duration: t.duration, coverID: "s\(i)",
                  album: t.album, largeCoverID: "L\(i)")
        }
        send(&s, .screenShape(.wide), now: 100)
        return s
    }

    func small(_ range: ClosedRange<Int>) -> Set<String> { Set(range.map { "s\($0)" }) }
    func large(_ range: ClosedRange<Int>) -> Set<String> { Set(range.map { "L\($0)" }) }

    @Test func atRestTheMiddleAlbumAndTwoOnEachSideAreLargeAndTheStripSmall() {
        let s = Self.wide()
        #expect(s.innerLook == .albums && s.top.screen == .main && s.current == nil)
        // Before CLA-402 none of these was in use: the main menu has no art here and no song plays.
        let used = s.coversInUse(large: true, now: 100)
        #expect(used.isSuperset(of: large(0...2)) && used.isDisjoint(with: large(3...19)))
        #expect(used.isSuperset(of: small(0...8)) && used.isDisjoint(with: small(9...19)))
        // The Mac draws no large covers.
        #expect(s.coversInUse(large: false, now: 100).isDisjoint(with: large(0...19)))
    }

    @Test func aNewMiddleAlbumIsInUseAndItsLargeCoverWhenTheStripStops() {
        var s = Self.wide()
        send(&s, .flowTap(index: 10), now: 101)
        // After the glide: album 10 in the middle, open or not.
        let used = s.coversInUse(large: true, now: 110)
        #expect(used.isSuperset(of: large(8...12)) && used.isDisjoint(with: large(0...7)))
        #expect(used.isSuperset(of: small(2...18)))
        send(&s, .flowTap(index: 10), now: 111)
        #expect(s.inner.open && s.coversInUse(large: true, now: 112).contains("L10"))
    }

    @Test func uprightNoneOfTheAlbumScreensCoversIsInUse() {
        var s = Self.wide()
        send(&s, .screenShape(.tall), now: 101)
        #expect(s.innerLook == .today && s.innerCoversInUse(large: true, now: 101).isEmpty)
    }

    @Test func aNewMiddleAlbumOrTheScreenShowingShiftsTheCoversAtOnce() {
        let before = Self.wide()
        var after = before
        send(&after, .flowTap(index: 3), now: 101)
        #expect(Store.coversShift(from: before, to: after))
        var upright = before
        send(&upright, .screenShape(.tall), now: 101)
        #expect(Store.coversShift(from: before, to: upright))
    }
}
