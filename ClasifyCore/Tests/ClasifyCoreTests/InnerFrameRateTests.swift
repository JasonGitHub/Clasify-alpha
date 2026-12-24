import Testing
@testable import ClasifyCore

/// #1241: the album screen asks for the fast rate while its strip or album moves, and never at rest.
@Suite struct InnerFrameRateTests {
    static func at(_ t: Double) -> Dependencies { Dependencies(now: { t }, random: { _ in 0 }) }

    /// Nine albums on the wide screen, album 4 in the middle, its glide from a tap at 100 rested by 103.
    static func resting() -> AppState {
        var s = AppState(platform: .phone)
        s.setupDone = true; s.signedIn = true
        s.service = .appleMusic; s.words = .appleMusic
        s.stack = [Frame(screen: .main)]
        let tracks = (0..<9).map { i in
            Track(id: "t\(i)", title: "t\(i)", artist: "a", duration: 100, coverID: "c\(i)",
                  album: Album(id: "applemusic:album:\(i)", name: "Album \(i)", artist: "Artist \(i)"))
        }
        s.library = [Playlist(id: Playlist.libraryID, name: "Library", tracks: tracks)]
        s.loadedTracks = [Playlist.libraryID]
        _ = reduce(&s, .screenShape(.wide), at(100))
        _ = reduce(&s, .flowTap(index: 4), at(100))
        return s
    }

    @Test func atRestNothingIsAsked() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) atRestNothingIsAsked") }

        let s = Self.resting()
        #expect(s.innerLook == .albums)
        #expect(InnerFrameRate.until(s, at: 103, reduceMotion: false) == nil)
    }

    @Test func aGlideAsksUntilItRests() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aGlideAsksUntilItRests") }

        var s = Self.resting()
        _ = reduce(&s, .flowTap(index: 6), Self.at(103))
        let glide = try #require(s.inner.glide)
        let rest = InnerFrameRate.restTime(glide)
        #expect(rest > 103 && rest <= 108)
        #expect(InnerFrameRate.until(s, at: 103, reduceMotion: false) == rest)
        #expect(InnerFrameRate.until(s, at: rest, reduceMotion: false) == nil)  // rested: nothing
        // Reduce Motion: the strip jumps, so nothing is asked.
        #expect(InnerFrameRate.until(s, at: 103, reduceMotion: true) == nil)
    }

    @Test func theOpenAndTheCloseAskUntilTheyRest() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theOpenAndTheCloseAskUntilTheyRest") }

        var s = Self.resting()
        _ = reduce(&s, .flowTap(index: 4), Self.at(103))  // opens
        let open = try #require(s.inner.move)
        #expect(InnerFrameRate.until(s, at: 103, reduceMotion: false) == InnerFrameRate.restTime(open))
        _ = reduce(&s, .albumClose, Self.at(110))
        let close = try #require(s.inner.move)
        #expect(InnerFrameRate.until(s, at: 110, reduceMotion: false) == InnerFrameRate.restTime(close))
        #expect(InnerFrameRate.until(s, at: 116, reduceMotion: false) == nil)
    }

    @Test func aFingerAsksForAMomentAfterEachMove() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFingerAsksForAMomentAfterEachMove") }

        var s = Self.resting()
        _ = reduce(&s, .flowDrag(travel: -0.2), Self.at(103))
        #expect(InnerFrameRate.until(s, at: 103, reduceMotion: false) == 103 + InnerFrameRate.fingerLinger)
        #expect(InnerFrameRate.until(s, at: 103, reduceMotion: true) == 103 + InnerFrameRate.fingerLinger)
        // The lift: the glide's rest, no more the finger's moment.
        _ = reduce(&s, .flowLift(velocity: 0), Self.at(103.1))
        let glide = s.inner.glide.map(InnerFrameRate.restTime)
        #expect(glide != nil && InnerFrameRate.until(s, at: 103.1, reduceMotion: false) == glide)
        // The page: open, rest, then a finger on it.
        var p = Self.resting()
        _ = reduce(&p, .flowTap(index: 4), Self.at(103))
        _ = reduce(&p, .pageDrag(progress: 0.7), Self.at(110))
        #expect(InnerFrameRate.until(p, at: 110, reduceMotion: false) == 110 + InnerFrameRate.fingerLinger)
    }

    @Test func noAlbumScreenAsksNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noAlbumScreenAsksNothing") }

        var s = Self.resting()
        _ = reduce(&s, .flowTap(index: 6), Self.at(103))
        _ = reduce(&s, .screenShape(.tall), Self.at(103))
        #expect(InnerFrameRate.until(s, at: 103, reduceMotion: false) == nil)
    }

    @Test func theRequestAsksUntilItsTimeAndNeverWhileHeld() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theRequestAsksUntilItsTimeAndNeverWhileHeld") }

        var r = FrameRateRequest(enabled: true)
        r.inner(until: 10.5, at: 10)
        #expect(r.innerOn(at: 10) && r.wanted(at: 10.4, gliding: false))
        #expect(!r.wanted(at: 10.5, gliding: false))  // it ends by itself
        let v = r.tick(at: 10.6, period: 1.0 / 120, gliding: false)
        #expect(!v)  // the link stops
        r.inner(until: 11, at: 10.7)
        r.inner(until: 10.8, at: 10.7)  // an earlier time ends it there
        #expect(!r.wanted(at: 10.9, gliding: false))
        r.inner(until: 9, at: 10)  // a time gone: nothing
        #expect(r.innerUntil == nil)
        r.inner(until: 12, at: 11)
        r.setHeld(true)
        #expect(!r.wanted(at: 11.5, gliding: false))  // the app away or dark: nothing
        var off = FrameRateRequest(enabled: false)
        off.inner(until: 12, at: 11)
        #expect(!off.wanted(at: 11.5, gliding: false))
    }

    @Test @MainActor func theSharedRequestStartsTheLinkOnlyWhenItAsks() {
        var clock = 10.0
        let shared = FrameRateRequests(enabled: true, now: { clock })
        var starts = 0
        shared.onMoveStart = { starts += 1 }
        shared.inner(until: 10.5)
        #expect(starts == 1)
        shared.inner(until: nil)
        #expect(!shared.request.wanted(at: 10.1, gliding: false) && starts == 1)
        clock = 11
        shared.inner(until: 10.9)  // already gone
        #expect(starts == 1)
        shared.setHeld(true)
        shared.inner(until: 12)
        #expect(starts == 1)
    }
}
