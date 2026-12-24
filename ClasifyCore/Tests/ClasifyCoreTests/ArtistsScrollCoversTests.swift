import Testing
@testable import ClasifyCore

/// CLA-399 (Reddit, 12-22): "When I was scrolling via artist none of the artwork was updating";
/// later: "it seems to be a loading cover artwork delay. If I leave it a while they eventually
/// load in". These tests scroll the Artists list as a person does and check that the covers on
/// the right follow the selected artist, on the Mac and on the phone, with each artist's songs
/// read as the app reads them (`.readArtTracks`, answered by `.artTracksRead`).
@Suite struct ArtistsScrollCoversTests {
    static let count = 6
    static func id(_ k: Int) -> String { "applemusic:artist:\(k)" }
    /// Artist k's songs: each with its own cover "a<k>-<j>".
    static func songs(_ k: Int) -> [Track] {
        (0..<5).map { Track(id: "s\(k)-\($0)", title: "", artist: "x", duration: 30, coverID: "a\(k)-\($0)") }
    }
    static let artists = (0..<count).map { Playlist(id: id($0), name: "Artist \($0)", tracks: []) }

    /// Artists open on Apple Music at `now`, its artists read; the first row is selected.
    static func onArtists(phone: Bool, now: Double = 200) -> AppState {
        var s = mainMenu()
        if phone { s.platform = .phone }
        send(&s, .libraryWords(.appleMusic))
        send(&s, .wheel(2), .select, .artistsLoaded(token: 1, artists: artists), now: now)
        return s
    }

    /// The artist number of the selected row.
    static func selected(_ s: AppState) -> Int? { number(s.halfRow) }

    /// The artist number of a row.
    static func number(_ row: Row?) -> Int? {
        guard case .artist(let id)? = row else { return nil }
        return Int(id.dropFirst("applemusic:artist:".count))
    }

    /// The covers on the right come from artist `k` only.
    static func shows(_ s: AppState, _ k: Int) -> Bool {
        !s.mainArt.isEmpty && s.mainArt.allSatisfy { $0.coverID?.hasPrefix("a\(k)-") == true }
    }

    /// Answers every artist read that `fx` started.
    static func answer(_ s: inout AppState, _ fx: [Effect], now: Double) {
        for case .readArtTracks(let token, let id) in fx {
            guard let k = Int(id.dropFirst("applemusic:artist:".count)) else { continue }
            send(&s, .artTracksRead(token: token, playlist: id, tracks: songs(k)), now: now)
        }
    }

    /// A scroll down the whole list, a step each 0.1 s (shorter than `artDelay`): the covers do not
    /// change during the scroll (as built), then follow the artist it stops on once its songs are
    /// read; a scroll back up to an artist read before shows that artist's covers with no read.
    @Test(arguments: [false, true]) func theCoversFollowTheArtistAScrollStopsOn(phone: Bool) throws {
        var s = Self.onArtists(phone: phone)
        var now = 200.0
        let first = try #require(Self.selected(s))
        now += 0.4
        Self.answer(&s, send(&s, .tick, now: now), now: now + 0.2)  // rests on the first row
        now += 0.2
        #expect(Self.shows(s, first), "the first artist's covers: \(s.mainArt.compactMap(\.coverID))")
        let atStart = s.mainArt
        for _ in 1..<Self.count {
            now += 0.1
            Self.answer(&s, send(&s, .wheel(1), now: now), now: now)
            Self.answer(&s, send(&s, .tick, now: now + 0.05), now: now + 0.05)
            #expect(s.mainArt == atStart, "a cover changed during the scroll at row \(Self.selected(s) ?? -1)")
        }
        let last = try #require(Self.selected(s))
        #expect(last != first)
        now += 0.4
        let fx = send(&s, .tick, now: now)
        #expect(fx.contains { if case .readArtTracks(_, Self.id(last)) = $0 { true } else { false } }, "no read for the artist it stopped on: \(fx)")
        Self.answer(&s, fx, now: now + 0.3)
        #expect(Self.shows(s, last), "after the stop, artist \(last)'s covers: \(s.mainArt.compactMap(\.coverID))")
        // Back up to the first artist, read before: its covers, with no read.
        for _ in 1..<Self.count { now += 0.1; send(&s, .wheel(-1), now: now) }
        #expect(Self.selected(s) == first)
        now += 0.4
        #expect(!send(&s, .tick, now: now).contains { if case .readArtTracks = $0 { true } else { false } })
        #expect(Self.shows(s, first), "back on the first artist: \(s.mainArt.compactMap(\.coverID))")
    }

    /// Short stops on each artist (0.4 s each), with reads that answer late (1 s): an answer for an
    /// artist the selection left never puts that artist's covers on the right, and the covers end
    /// on the artist the person stays on.
    @Test(arguments: [false, true]) func lateReadsForPassedArtistsNeverShowAndTheLastStopWins(phone: Bool) throws {
        var s = Self.onArtists(phone: phone)
        var now = 200.0
        var pending: [(at: Double, fx: [Effect])] = []
        func deliver(until t: Double) {
            for p in pending where p.at <= t {
                let before = s.mainArt
                Self.answer(&s, p.fx, now: p.at)
                // The covers follow `artRow`, the row the selection rested on (`artDelay`).
                if s.mainArt != before, let k = Self.number(s.artRow) {
                    #expect(Self.shows(s, k), "an answer showed covers \(s.mainArt.compactMap(\.coverID)) while the covers' row is \(k)")
                }
            }
            pending.removeAll { $0.at <= t }
        }
        for step in 0..<Self.count {
            if step > 0 {
                now += 0.05
                deliver(until: now)
                pending.append((now + 1, send(&s, .wheel(1), now: now)))
            }
            now += 0.4
            deliver(until: now)
            pending.append((now + 1, send(&s, .tick, now: now)))
        }
        let last = try #require(Self.selected(s))
        now += 2
        deliver(until: now)
        _ = send(&s, .tick, now: now)
        #expect(Self.shows(s, last), "the covers end on artist \(last): \(s.mainArt.compactMap(\.coverID))")
    }
}
