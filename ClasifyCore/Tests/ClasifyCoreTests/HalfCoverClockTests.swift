import Foundation
import Synchronization
import Testing
@testable import ClasifyCore

/// CLA-399 (log only): the half screens' cover time lines. CLA-401: no list ID or name in the
/// play log lines that name a list.
@Suite struct HalfCoverClockTests {
    /// Artist IDs that hold names, as an outside artist's does (CLA-250 step E, the 151 log).
    static let a = "applemusic:artist:Hidden Name Band"
    static let b = "applemusic:artist:Other Hidden Singer"
    static let artists = [Playlist(id: a, name: "Hidden Name Band", tracks: []), Playlist(id: b, name: "Other Hidden Singer", tracks: [])]

    /// Artists open on Apple Music, its two artists read, the first one selected, none of their songs read.
    func onArtists(now: Double = 200) -> AppState {
        var s = mainMenu()
        send(&s, .libraryWords(.appleMusic))
        send(&s, .wheel(2), .select, .artistsLoaded(token: 1, artists: Self.artists), now: now)
        return s
    }

    @Test func theLineSaysWhereTheTimeWent() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLineSaysWhereTheTimeWent") }

        var w = HalfCoverWatch()
        w.rest(.artist("x"), at: 10)
        w.readStarted("x", waiting: 2, at: 10.1)
        w.library("x", .init(orderMs: 12, running: false, songs: 148))
        #expect(w.readEnded("x", selected: .artist("x"), at: 10.71) == nil)  // still selected: no late line
        #expect(w.shown("c1", at: 10.8) == nil)  // nothing picked yet
        w.picked(["c1", "c1-large"], row: .artist("x"))
        w.arrived("c9", source: "disk")  // not one of its covers
        w.arrived("c1-large", source: "network")
        #expect(w.shown("c9", at: 10.8) == nil)
        #expect(w.shown("c1-large", at: 10.84)
            == "artist covers: rest -> first cover 840 ms (read 610 ms, order 12 ms, library read running no, reads waiting 2, cover network), library 148 songs")
        #expect(w.watch == nil && w.shown("c1-large", at: 11) == nil)  // one line per rest
    }

    @Test func aRowWithKnownSongsHasNoReadAndACoverFromMemory() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aRowWithKnownSongsHasNoReadAndACoverFromMemory") }

        var w = HalfCoverWatch()
        w.rest(.playlist("p"), at: 5)
        w.picked(["c1"], row: .playlist("p"))
        #expect(w.shown("c1", at: 5.02)
            == "playlist covers: rest -> first cover 20 ms (read none, order -, library read running -, reads waiting -, cover memory), library - songs")
    }

    @Test func aReadForARowTheSelectionLeftSaysSo() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aReadForARowTheSelectionLeftSaysSo") }

        var w = HalfCoverWatch()
        w.rest(.artist("x"), at: 1)
        w.readStarted("x", waiting: 0, at: 1)
        w.rest(.artist("y"), at: 1.5)
        w.readStarted("y", waiting: 1, at: 1.5)
        #expect(w.readEnded("x", selected: .artist("y"), at: 2.2) == "artist covers: late for a passed artist, read 1200 ms, reads waiting 0")
        #expect(w.readEnded("x", selected: .artist("y"), at: 2.3) == nil)  // once
        #expect(w.readEnded("y", selected: .artist("y"), at: 2.5) == nil)
        w.rest(nil, at: 3)  // a row with no list
        #expect(w.watch == nil)
    }

    @Test func theSourceWords() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSourceWords") }

        #expect(HalfCoverWatch.source(library: true, how: "from disk") == "library")
        #expect(HalfCoverWatch.source(library: false, how: "from disk") == "disk")
        #expect(HalfCoverWatch.source(library: false, how: "from network, 2000 bytes") == "network")
    }

    /// The Store feeds the clock from the state: a rest, the read's start and end, the picks.
    /// The first artist's read answers after the selection moved on: the late line.
    @MainActor @Test func theStoreFeedsTheClockFromTheState() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStoreFeedsTheClockFromTheState") }

        let clock = HalfCoverClock()
        var s = onArtists()
        func step(_ action: Action, now: Double) -> String? {
            let before = s
            let fx = send(&s, action, now: now)
            return Store.logHalfCovers(action, from: before, to: s, effects: fx, clock: clock)
        }
        let first = s.halfRow
        #expect(step(.tick, now: 200.4) == nil)  // rests on the first artist: its read starts
        #expect(s.artRow == first && !clock.watching)
        guard case .artist(let one)? = first, let tokenOne = s.artReads[one] else { Issue.record("no read"); return }
        let waitingOne = s.artReads.count - 1  // the All list's quiet read from the open may still run
        #expect(step(.wheel(1), now: 200.5) == nil)
        #expect(step(.tick, now: 201) == nil)  // rests on the second: its read starts too
        guard case .artist(let two)? = s.artRow, let tokenTwo = s.artReads[two], two != one else { Issue.record("no second read"); return }
        let waitingTwo = s.artReads.count - 1
        let covers = ReducerTests.focusCovers.tracks
        let late = step(.artTracksRead(token: tokenOne, playlist: one, tracks: covers), now: 201.2)
        #expect(late?.hasPrefix("artist covers: late for a passed artist, read ") == true, "\(late ?? "nil")")
        #expect(late?.hasSuffix(", reads waiting \(waitingOne)") == true, "\(late ?? "nil")")
        #expect(!clock.watching)  // the second artist's covers are not picked yet
        #expect(step(.artTracksRead(token: tokenTwo, playlist: two, tracks: covers), now: 201.4) == nil)
        #expect(clock.watching && !s.mainArt.isEmpty)
        let id = s.mainArt[0].coverID ?? ""
        clock.arrived(id, source: "disk")
        let line = clock.shown(id) ?? ""
        #expect(line.hasPrefix("artist covers: rest -> first cover ") && line.contains("reads waiting \(waitingTwo), cover disk)"), "\(line)")
        #expect(!clock.watching && clock.shown(id) == nil)
        for text in [late ?? "", line] { #expect(!text.contains("Hidden") && !text.contains("applemusic:")) }
    }

    /// Codex on #1156: the iPhone panel waits for the large cover, so a default cover in memory
    /// (the lock card's or a list's lookup) writes no line; the large one does. The Mac waits for the default one.
    @MainActor @Test func theLineWaitsForTheCoverThePanelShows() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLineWaitsForTheCoverThePanelShows") }

        for platform in [Platform.phone, .mac] {
            let clock = HalfCoverClock()
            var s = onArtists()
            s.platform = platform
            func step(_ action: Action, now: Double) {
                let before = s
                let fx = send(&s, action, now: now)
                _ = Store.logHalfCovers(action, from: before, to: s, effects: fx, clock: clock)
            }
            step(.tick, now: 200.4)
            guard case .artist(let one)? = s.artRow, let token = s.artReads[one] else { Issue.record("no read"); return }
            let covers = (0..<4).map { Track(id: "t\($0)", title: "", artist: "x", duration: 30, coverID: "small\($0)", largeCoverID: "large\($0)") }
            step(.artTracksRead(token: token, playlist: one, tracks: covers), now: 201)
            guard let first = s.mainArt.first, let small = first.coverID, let large = first.largeCoverID else { Issue.record("no picks"); return }
            if platform == .phone {
                #expect(clock.shown(small) == nil && clock.watching, "small in memory, large not: no line yet")
                #expect(clock.shown(large)?.hasPrefix("artist covers: rest -> first cover ") == true)
            } else {
                #expect(clock.shown(large) == nil && clock.watching)
                #expect(clock.shown(small)?.hasPrefix("artist covers: rest -> first cover ") == true)
            }
        }
    }

    /// Codex on #1156: leaving the half screen ends the watch, and a read that answers after it
    /// is late, though `artRow` keeps the row there.
    @MainActor @Test func leavingTheHalfScreenEndsTheWatch() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) leavingTheHalfScreenEndsTheWatch") }

        let clock = HalfCoverClock()
        var s = onArtists()
        func step(_ action: Action, now: Double) -> String? {
            let before = s
            let fx = send(&s, action, now: now)
            return Store.logHalfCovers(action, from: before, to: s, effects: fx, clock: clock)
        }
        #expect(step(.tick, now: 200.4) == nil)  // rests on the first artist: its read starts
        guard case .artist(let one)? = s.artRow, let token = s.artReads[one] else { Issue.record("no read"); return }
        #expect(step(.menu, now: 200.6) == nil)  // back to the main menu: the watch ends
        #expect(s.top.screen == .main && s.artReads[one] == token)
        let late = step(.artTracksRead(token: token, playlist: one, tracks: ReducerTests.focusCovers.tracks), now: 201)
        #expect(late?.hasPrefix("artist covers: late for a passed artist, read ") == true, "\(late ?? "nil")")
        #expect(!clock.watching)
        for id in ReducerTests.focusCovers.tracks.compactMap(\.coverID) { #expect(clock.shown(id) == nil) }  // no line on another screen
    }

    /// CLA-401: an artist ID that holds a name: no play log line holds the name or the raw ID.
    @MainActor @Test func noPlayLogLineNamesAList() async {
        let library = FakeLibrary()
        library.words = .appleMusic
        let log = PlayLog()
        log.start()
        func store(_ s: AppState, now: @escaping @Sendable () -> Double) -> Store {
            let store = Store(player: FakePlayer(), library: library, state: s, env: Dependencies(now: now, random: { _ in 0 }), platform: .phone)
            store.playLog = log
            store.halfCovers = HalfCoverClock()
            return store
        }
        // An artist opens: its read ("read list ... start/end").
        store(onArtists(), now: { 200.1 }).send(.select)
        // An artist's songs read, then one played: "send load track ... list ...".
        var s = onArtists()
        guard case .artist(let one)? = s.halfRow else { Issue.record("no artist row"); return }
        let open = send(&s, .select, now: 201)
        guard case .fetchTracks(let token, _)? = open.first(where: { if case .fetchTracks = $0 { true } else { false } }) else {
            Issue.record("no read \(open)"); return
        }
        send(&s, .tracksLoaded(token: token, playlist: one, tracks: focus.tracks), now: 202)
        store(s, now: { 203 }).send(.select)
        // The selection rests on the other artist: its quiet read ("quiet read ...").
        let clock = TestNow(200.1)
        let browse = store(onArtists(), now: { clock.now })
        browse.send(.wheel(1))
        clock.now = 201
        browse.send(.tick)
        for _ in 0..<50 where !log.text.contains("read list an artist end") { await Task.yield() }
        let text = log.text
        #expect(text.contains("send load track") && text.contains(" list an artist row 0 on songs "), "\(text)")
        #expect(text.contains("quiet read an artist, from tick") && text.contains("quiet read start an artist"), "\(text)")
        #expect(text.contains("read list an artist start") && text.contains("read list an artist end"), "\(text)")
        #expect(!text.contains("Hidden") && !text.contains("applemusic:artist:"), "\(text)")
    }
}

/// A clock that a test moves.
private final class TestNow: Sendable {
    private let value: Mutex<Double>
    init(_ start: Double) { value = Mutex(start) }
    var now: Double {
        get { value.withLock { $0 } }
        set { value.withLock { $0 = newValue } }
    }
}
