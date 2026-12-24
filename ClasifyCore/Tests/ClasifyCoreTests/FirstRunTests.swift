import Testing
@testable import ClasifyCore

/// iPhone first run "Fade in" (Jason's build OK 05:55 JST 12-18, mock 26; CTO plan review
/// 21:00 UTC 12-17). Covers flow (Jason's build OK 12:26 JST 12-19, CTO plan review): "You’re
/// all set" shows when the app is ready (library, playlists with covers, All list and its covers,
/// first main menu covers), at the earliest 4.95 s and at the latest 12 s after Allow; the fade
/// starts 1.5 s later and lasts 2.15 s; the main menu comes with a fade. All on state times.
@Suite struct FirstRunTests {
    /// A new phone with Apple Music, as the Store gives it.
    func newPhone() -> AppState {
        var s = AppState(platform: .phone)
        s.service = .appleMusic
        send(&s, .libraryWords(.appleMusic))
        return s
    }

    /// Hello, the press, and Allow at 103. The first read's screen is on top.
    func allowed(_ s: inout AppState) -> [Effect] {
        send(&s, .launch, .restored(token: 1, ok: false), now: 100)
        send(&s, .select, now: 101)  // Hello: the Apple Music login starts
        return send(&s, .authDone(token: s.top.token, ok: true), now: 103)
    }

    func read(_ s: inout AppState, _ tracks: [Track]?, now: Double) {
        send(&s, .tracksLoaded(token: s.top.token, playlist: s.albumsList, tracks: tracks), now: now)
    }

    /// A playlist with its cover.
    let covered = Playlist(id: "focus", name: "Focus", tracks: [], trackCount: 8, coverID: "cover-f")

    /// Covers flow: the parts of ready after the library's read, at `now`: the playlist list with
    /// its covers, the All list, then the first main menu's covers (asked once the first three are
    /// in).
    func otherParts(_ s: inout AppState, now: Double) {
        send(&s, .playlistsRefreshed([covered]), now: now)
        if let all = s.artReads[Playlist.allSongsID] {
            send(&s, .artTracksRead(token: all, playlist: Playlist.allSongsID, tracks: songs), now: now)
        }
        send(&s, .firstRunMenuCoversLoaded, now: now)
    }

    func on(_ body: () -> Void) { AppState.$firstRunFadeOn.withValue(true, operation: body) }
    /// PR C: the phone has the look. The built setup is still there with the flag off.
    func off(_ body: () -> Void) { AppState.$firstRunFadeOn.withValue(false, operation: body) }

    /// Albums known by their covers only.
    func albums(_ covers: String...) -> [FirstRunAlbum] { covers.map { FirstRunAlbum(cover: $0) } }

    func close(_ a: Double?, _ b: Double) -> Bool { a.map { abs($0 - b) < 1e-9 } ?? false }

    let songs = [
        Track(id: "a1", title: "a1", artist: "x", duration: 10, coverID: "cover-a"),
        Track(id: "a2", title: "a2", artist: "x", duration: 10, coverID: "cover-a"),
        Track(id: "b1", title: "b1", artist: "y", duration: 10, coverID: "cover-b"),
        Track(id: "c1", title: "c1", artist: "z", duration: 10),
    ]

    @Test func onlyThePhoneHasTheLook() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyThePhoneHasTheLook") }

        #expect(Features(.phone).firstRunFade && !Features(.mac).firstRunFade && !Features(.macStore).firstRunFade)
        #expect(newPhone().firstRunFade && !AppState(platform: .mac).firstRunFade)
    }

    @Test func withTheFlagOffThePhoneKeepsTheBuiltSetup() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) withTheFlagOffThePhoneKeepsTheBuiltSetup") }

        off {
            var s = newPhone()
            let fx = allowed(&s)
            #expect(!fx.contains(.firstRunCovers(limit: FirstRunFlow.coverLimit)) && s.firstRun.startAt == nil)
            #expect(s.navMove != .fade)
            send(&s, .playlistsRefreshed([focusInfo]), now: 104)
            read(&s, songs, now: 110)
            if s.namesHold > 0 { send(&s, .tick, now: s.namesHold) }
            #expect(s.setupDone && s.beatUntil > 0 && s.top.screen == .yourMusic)
            send(&s, .tick, now: s.beatUntil)
            #expect(s.stack == [Frame(screen: .main)] && s.navMove == .push)
        }
    }

    /// PR C: Hello does not slide away at Allow. The flow draws Hello letting go of its light,
    /// so the move to the first read's screen is the fade (no slide, no animation).
    @Test func allowLeavesHelloWithTheFadeNotASlide() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) allowLeavesHelloWithTheFadeNotASlide") }

        on {
            var s = newPhone()
            _ = allowed(&s)
            #expect(s.top.screen == .yourMusic && s.navMove == .fade)
        }
    }

    @Test func allowStartsTheFlowAndTheSmallCoversRead() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) allowStartsTheFlowAndTheSmallCoversRead") }

        on {
            var s = newPhone()
            let fx = allowed(&s)
            #expect(s.top.screen == .yourMusic && s.top.loading)
            #expect(s.firstRun.startAt == 103 && close(s.firstRun.writeEnd, 107.35))
            #expect(fx.contains(.firstRunCovers(limit: FirstRunFlow.coverLimit)) && fx.contains(.fetchTracks(token: s.top.token, playlist: s.albumsList)))
            // Covers flow: nothing is ready yet, so the times are the cap's.
            #expect(s.firstRun.readyAt == nil && close(s.firstRun.allSetAt, 115) && close(s.firstRun.exitAt, 116.5))
            #expect(!s.firstRunDue(at: 116.4) && s.firstRunDue(at: 116.5))
        }
    }

    /// Codex on set #1011: the account changes after the first read and before the exit, and
    /// the new account has no access. The access screen stays; the exit does not put the main
    /// menu over it with no login, and the flow is over.
    @Test func anAccountChangeBeforeTheExitKeepsTheAccessScreen() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAccountChangeBeforeTheExitKeepsTheAccessScreen") }

        on {
            var s = newPhone()
            _ = allowed(&s)
            read(&s, songs, now: 105)
            otherParts(&s, now: 105)
            #expect(s.setupDone && s.signedIn && close(s.firstRun.exitAt, 109.45))
            send(&s, .accountChanged, now: 106)
            send(&s, .accessDenied(token: s.authAttempt), now: 107)
            #expect(s.top.screen == .accessOff && !s.signedIn)
            #expect(!s.firstRunDue(at: 109.45))
            send(&s, .tick, now: 109.45)
            #expect(s.top.screen == .accessOff && !s.signedIn)
        }
    }

    /// Ready at 3 s: "You’re all set" at the earliest, 4.95 s; the fade at 6.45 s, over at 8.6 s.
    @Test func anAppReadyAt3sSaysAllSetAt4_95sAndFadesAt6_45s() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAppReadyAt3sSaysAllSetAt4_95sAndFadesAt6_45s") }

        on {
            var s = newPhone()
            _ = allowed(&s)
            read(&s, songs, now: 105)  // the playlist list is still read: no names hold in the flow
            #expect(s.setupDone && s.beatUntil == 0 && s.namesHold == 0 && s.firstRun.libraryAt == 105)
            #expect(s.firstRun.readyAt == nil && close(s.firstRun.allSetAt, 115))  // the other parts still run
            otherParts(&s, now: 106)
            #expect(close(s.firstRun.playlistsAt, 106) && close(s.firstRun.allAt, 106) && close(s.firstRun.menuCoversAt, 106))
            #expect(close(s.firstRun.readyAt, 106) && !s.firstRun.capped)
            #expect(close(s.firstRun.allSetAt, 107.95) && close(s.firstRun.exitAt, 109.45) && close(s.firstRun.doneAt, 111.6))
            #expect(!s.firstRunSaysAllSet(at: 107.9) && s.firstRunSaysAllSet(at: 107.95))
            send(&s, .tick, now: 108)
            #expect(s.top.screen == .yourMusic && !s.firstRunDue(at: 109.4) && s.tickDue(at: 109.45))
            send(&s, .tick, now: 109.45)
            #expect(s.stack == [Frame(screen: .main)] && s.navMove == .fade && s.firstRun.exited && !s.firstRunDue(at: 300))
            #expect(s.firstRun.lateRead == nil)  // the library was in
        }
    }

    /// Ready at 10 s: "You’re all set" then, the fade 1.5 s later.
    @Test func anAppReadyAt10sSaysAllSetThenAndFades1_5sLater() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAppReadyAt10sSaysAllSetThenAndFades1_5sLater") }

        on {
            var s = newPhone()
            _ = allowed(&s)
            send(&s, .tick, now: 110)
            #expect(s.top.screen == .yourMusic && s.top.loading && !s.setupDone)  // the flow waits
            read(&s, songs, now: 113)
            otherParts(&s, now: 113)
            #expect(close(s.firstRun.readyAt, 113) && close(s.firstRun.allSetAt, 113) && close(s.firstRun.exitAt, 114.5))
            #expect(close(s.firstRun.doneAt, 116.65))
            send(&s, .tick, now: 114.4)
            #expect(s.top.screen == .yourMusic)
            send(&s, .tick, now: 114.5)
            #expect(s.stack == [Frame(screen: .main)] && s.navMove == .fade)
            read(&s, songs, now: 114.6)  // a late second answer changes nothing
            #expect(s.firstRun.libraryAt == 113)
        }
    }

    /// Never ready: "You’re all set" at the 12 s cap, the main menu at 13.5 s while the first read
    /// goes on. Its late answer fills the library and ends setup quietly (CTO 12-19).
    @Test func anAppNeverReadyLeavesAtTheCapAndItsLateReadFillsTheLibrary() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAppNeverReadyLeavesAtTheCapAndItsLateReadFillsTheLibrary") }

        on {
            var s = newPhone()
            _ = allowed(&s)
            let token = s.top.token
            #expect(close(s.firstRun.allSetAt, 115) && close(s.firstRun.exitAt, 116.5) && close(s.firstRun.doneAt, 118.65))
            #expect(!s.firstRunSaysAllSet(at: 114.9) && s.firstRunSaysAllSet(at: 115) && s.firstRun.capped)
            send(&s, .tick, now: 116.5)
            #expect(s.stack == [Frame(screen: .main)] && s.navMove == .fade && s.firstRun.exited)
            #expect(s.firstRun.lateRead == token && !s.setupDone)
            send(&s, .tracksLoaded(token: token, playlist: s.albumsList, tracks: songs), now: 120)
            #expect(s.setupDone && s.loadedTracks.contains(s.albumsList) && s.firstRun.lateRead == nil)
            #expect(s.stack == [Frame(screen: .main)] && !s.top.error && !s.top.loading && s.beatUntil == 0)
            #expect(s.tourOn)  // Codex P2: the tour starts once setup is done (the cap skipped its start)
        }
        // A late failure: the main menu stays, with no error screen.
        on {
            var s = newPhone()
            _ = allowed(&s)
            let token = s.top.token
            send(&s, .tick, now: 116.5)
            send(&s, .tracksLoaded(token: token, playlist: s.albumsList, tracks: nil), now: 120)
            #expect(s.stack == [Frame(screen: .main)] && !s.top.error && !s.setupDone && s.firstRun.lateRead == nil && !s.tourOn)
        }
    }

    /// Each part can be the last one: ready is the last of them.
    @Test func readyIsTheLastPart() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) readyIsTheLastPart") }

        on {  // the library last
            var s = newPhone()
            _ = allowed(&s)
            send(&s, .playlistsRefreshed([covered]), now: 104)
            send(&s, .artTracksRead(token: s.artReads[Playlist.allSongsID] ?? -1, playlist: Playlist.allSongsID, tracks: songs), now: 105)
            #expect(s.firstRun.menuCovers == nil)  // asked only once the library is in too
            read(&s, songs, now: 110)
            #expect(s.firstRun.menuCovers?.isEmpty == false && s.firstRun.readyAt == nil)
            send(&s, .firstRunMenuCoversLoaded, now: 110.5)
            #expect(close(s.firstRun.readyAt, 110.5) && close(s.firstRun.allSetAt, 110.5))
        }
        on {  // a playlist list with a playlist with no cover yet waits for the All list
            var s = newPhone()
            _ = allowed(&s)
            read(&s, songs, now: 104)
            send(&s, .playlistsRefreshed([focusInfo]), now: 104.5)
            #expect(s.firstRun.playlistsAt == nil && s.firstRun.readyAt == nil)
        }
        on {  // the All list ends the playlists part too (it read every playlist's songs)
            var s = newPhone()
            _ = allowed(&s)
            read(&s, songs, now: 104)
            send(&s, .playlistsRefreshed([focusInfo]), now: 104.5)
            send(&s, .artTracksRead(token: s.artReads[Playlist.allSongsID] ?? -1, playlist: Playlist.allSongsID, tracks: songs), now: 108)
            #expect(close(s.firstRun.playlistsAt, 108) && close(s.firstRun.allAt, 108))
            #expect(s.firstRun.menuCovers?.isEmpty == false)  // asked at once
        }
    }

    /// A part that failed, or was not started, counts as ended.
    @Test func aFailedOrSkippedPartCountsAsEnded() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedOrSkippedPartCountsAsEnded") }

        on {  // the playlist list and the All read failed
            var s = newPhone()
            _ = allowed(&s)
            read(&s, songs, now: 104)
            send(&s, .playlistsRefreshed(nil), now: 104.2)
            send(&s, .artTracksRead(token: s.artReads[Playlist.allSongsID] ?? -1, playlist: Playlist.allSongsID, tracks: nil), now: 104.4)
            #expect(close(s.firstRun.playlistsAt, 104.2) && close(s.firstRun.allAt, 104.4) && s.firstRun.allFailed)
            send(&s, .firstRunMenuCoversLoaded, now: 104.6)
            #expect(close(s.firstRun.readyAt, 104.6) && close(s.firstRun.allSetAt, 107.95))
        }
        on {  // Codex P2: the All read failed before the playlist list came, with a playlist with no cover
            var s = newPhone()
            _ = allowed(&s)
            read(&s, songs, now: 104)
            send(&s, .artTracksRead(token: s.artReads[Playlist.allSongsID] ?? -1, playlist: Playlist.allSongsID, tracks: nil), now: 104.2)
            send(&s, .playlistsRefreshed([focusInfo]), now: 104.5)
            #expect(close(s.firstRun.playlistsAt, 104.5) && s.firstRun.menuCovers != nil)
        }
        on {  // offline at Allow: the All read is not started
            var s = newPhone()
            send(&s, .launch, .restored(token: 1, ok: false), now: 100)
            send(&s, .select, now: 101)
            s.offline = true
            let fx = send(&s, .authDone(token: s.top.token, ok: true), now: 103)
            #expect(allRead(fx) == nil && close(s.firstRun.allAt, 103) && s.firstRun.allSkipped)
        }
        on {  // no main menu covers to load: that part ends at once
            var s = newPhone()
            _ = allowed(&s)
            let bare = [Track(id: "n1", title: "n1", artist: "x", duration: 10)]
            read(&s, bare, now: 104)
            send(&s, .playlistsRefreshed([focusInfo]), now: 104)  // no cover anywhere (the All list ends the part)
            let fx = send(&s, .artTracksRead(token: s.artReads[Playlist.allSongsID] ?? -1, playlist: Playlist.allSongsID, tracks: bare), now: 104)
            #expect(s.firstRun.menuCovers == [] && close(s.firstRun.menuCoversAt, 104) && close(s.firstRun.readyAt, 104))
            #expect(!fx.contains { if case .firstRunMenuCovers = $0 { true } else { false } })
        }
    }

    /// The first main menu's covers load before it shows (`Effect.firstRunMenuCovers`), and the
    /// main menu keeps that set when it opens from the flow.
    @Test func theMainMenuOpensWithTheCoversItLoaded() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMainMenuOpensWithTheCoversItLoaded") }

        on {
            var s = newPhone()
            _ = allowed(&s)
            read(&s, songs, now: 104)
            send(&s, .playlistsRefreshed([covered]), now: 104)
            let fx = send(&s, .artTracksRead(token: s.artReads[Playlist.allSongsID] ?? -1, playlist: Playlist.allSongsID, tracks: songs), now: 104)
            let covers = s.firstRun.menuCovers ?? []
            #expect(!covers.isEmpty && fx.contains(.firstRunMenuCovers(covers)) && s.firstRun.menuCoversAt == nil)
            send(&s, .firstRunMenuCoversLoaded, now: 105)
            send(&s, .firstRunMenuCoversLoaded, now: 106)  // a second answer keeps the time
            #expect(close(s.firstRun.menuCoversAt, 105))
            send(&s, .tick, now: 109.45)
            #expect(s.top.screen == .main && s.artSeed == s.firstRun.menuSeed)
            #expect(Set(s.mainArt.compactMap(\.coverID)) == Set(covers))
        }
        on {  // Codex P2: a late reread changes the pool before the exit: the loaded set stays
            var s = newPhone()
            _ = allowed(&s)
            let many = (0..<12).map { Track(id: "m\($0)", title: "m\($0)", artist: "a\($0)", duration: 10, coverID: "cover-m\($0)") }
            read(&s, many, now: 104)
            send(&s, .playlistsRefreshed([covered]), now: 104)
            send(&s, .artTracksRead(token: s.artReads[Playlist.allSongsID] ?? -1, playlist: Playlist.allSongsID, tracks: many), now: 104)
            let covers = s.firstRun.menuCovers ?? []
            #expect(covers.count == 8)
            send(&s, .firstRunMenuCoversLoaded, now: 105)
            send(&s, .libraryStale, now: 105.5)
            let more = (0..<6).map { Playlist(id: "p\($0)", name: "P\($0)", tracks: [], trackCount: 3, coverID: "cover-p\($0)") }
            send(&s, .playlistsRefreshed([covered] + more), now: 106)
            send(&s, .tick, now: 109.45)
            #expect(s.top.screen == .main && Set(s.mainArt.compactMap(\.coverID)) == Set(covers))
        }
        off {  // the flag off: the action changes nothing
            var s = newPhone()
            _ = allowed(&s)
            send(&s, .firstRunMenuCoversLoaded, now: 104)
            #expect(s.firstRun.menuCoversAt == nil)
        }
    }

    /// The play log line at the fade's start: each part's time, ready, all set and the cap.
    @Test func theReadyLineGivesEachPartsTime() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theReadyLineGivesEachPartsTime") }

        var flow = FirstRunFlow(startAt: 100)
        flow.libraryAt = 101.2; flow.playlistsAt = 101.5; flow.allAt = 102; flow.menuCoversAt = 102.5
        var exited = flow
        exited.exited = true
        #expect(exited.readyLine(before: flow) == "first run ready: library 1200 ms, playlists 1500 ms, all 2000 ms, cover list 2000 ms, menu covers 2500 ms, ready 2500 ms, all set 4950 ms, capped no")
        #expect(exited.readyLine(before: exited) == nil && flow.readyLine(before: flow) == nil)
        var capped = FirstRunFlow(startAt: 100)
        capped.libraryAt = 101; capped.allAt = 101; capped.allSkipped = true
        var cappedOut = capped
        cappedOut.exited = true
        #expect(cappedOut.readyLine(before: capped) == "first run ready: library 1000 ms, playlists -, all 1000 ms (not started), cover list 1000 ms, menu covers -, ready -, all set 12000 ms, capped yes")
    }

    @Test func aFailedReadFadesToTheBuiltErrorScreenAtTheEndOfTheWriting() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedReadFadesToTheBuiltErrorScreenAtTheEndOfTheWriting") }

        on {
            var s = newPhone()
            _ = allowed(&s)
            read(&s, nil, now: 105)
            #expect(s.top.screen == .yourMusic && s.top.error && s.firstRun.failedAt == 105)
            #expect(s.firstRun.allSetAt == nil && close(s.firstRun.exitAt, 107.95) && !s.firstRunSaysAllSet(at: 200))
            // The writing still covers the error screen: Center does not retry yet (Codex P2).
            let fx = send(&s, .select, now: 106)
            #expect(s.top.error && !s.top.loading && !fx.contains { if case .fetchTracks = $0 { true } else { false } })
            send(&s, .tick, now: 107.95)
            #expect(s.top.screen == .yourMusic && s.top.error && s.firstRun.exited && !s.firstRunDue(at: 300))
            // A retry on the built screen is the built setup: its beat, then the push. The
            // playlist list is read, so the names hold ends.
            send(&s, .playlistsRefreshed([focusInfo]), now: 119)
            send(&s, .select, now: 120)
            if s.top.loading { read(&s, songs, now: 121) }
            if s.namesHold > 0 && s.namesHold.isFinite { send(&s, .tick, now: s.namesHold) }
            if s.setupDone { #expect(s.beatUntil > 0) }
        }
    }

    @Test func aFailureAfterTheWritingFadesOutAtOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailureAfterTheWritingFadesOutAtOnce") }

        on {
            var s = newPhone()
            _ = allowed(&s)
            read(&s, nil, now: 115)
            #expect(s.firstRun.exitAt == 115 && s.tickDue(at: 115))
        }
    }

    @Test func centerWaitsForAllSetThenLeavesAtOnceAndMenuDoesNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) centerWaitsForAllSetThenLeavesAtOnceAndMenuDoesNothing") }

        on {
            var s = newPhone()
            _ = allowed(&s)
            send(&s, .select, .menu, now: 104)  // the writing runs its full time
            #expect(s.top.screen == .yourMusic && s.firstRun.skipAt == nil)
            read(&s, songs, now: 105)
            otherParts(&s, now: 105)
            send(&s, .select, .menu, now: 107.9)  // ready, but "You’re all set" is not shown yet
            #expect(s.top.screen == .yourMusic && s.firstRun.skipAt == nil)
            send(&s, .select, now: 108)
            #expect(s.stack == [Frame(screen: .main)] && s.navMove == .fade && s.firstRun.exitAt == 108)
        }
    }

    @Test func aLateTickAfterTheBackgroundGoesToTheMenuOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLateTickAfterTheBackgroundGoesToTheMenuOnce") }

        on {
            var s = newPhone()
            _ = allowed(&s)
            read(&s, songs, now: 105)
            #expect(s.tickDue(at: 300))
            send(&s, .tick, now: 300)
            let seq = s.navSeq
            #expect(s.stack == [Frame(screen: .main)] && s.navMove == .fade)
            send(&s, .tick, now: 301)
            #expect(s.navSeq == seq && s.top.screen == .main)
        }
    }

    @Test func anEmptyLibraryIsTheNormalPathWithNoCovers() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anEmptyLibraryIsTheNormalPathWithNoCovers") }

        on {
            var s = newPhone()
            _ = allowed(&s)
            send(&s, .firstRunCovers([]), now: 104)
            read(&s, [], now: 105)
            #expect(s.setupDone && s.firstRun.covers.isEmpty && s.firstRun.coversAt == nil && close(s.firstRun.exitAt, 116.5))
        }
    }

    @Test func theSmallReadsCoversLeadAndTheSongsCoversFollowOnceEach() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSmallReadsCoversLeadAndTheSongsCoversFollowOnceEach") }

        on {
            var s = newPhone()
            _ = allowed(&s)
            send(&s, .firstRunCovers(albums("cover-b", "cover-x", "cover-x")), now: 104.2)
            #expect(s.firstRun.covers == ["cover-b", "cover-x"] && s.firstRun.coversAt == 104.2)
            read(&s, songs, now: 105)
            #expect(s.firstRun.covers == ["cover-b", "cover-x", "cover-a"] && s.firstRun.coversAt == 104.2)
            send(&s, .tick, now: 116.5)
            send(&s, .firstRunCovers(albums("late")), now: 117)  // after the exit: nothing
            #expect(!s.firstRun.covers.contains("late"))
        }
        // The songs first, the small read later: the small read's covers still lead.
        on {
            var s = newPhone()
            _ = allowed(&s)
            read(&s, songs, now: 104)
            send(&s, .firstRunCovers(albums("cover-x", "cover-a")), now: 104.5)
            #expect(s.firstRun.covers == ["cover-x", "cover-a", "cover-b"] && s.firstRun.coversAt == 104)
            let many = (0..<130).map { FirstRunAlbum(cover: "c\($0)") }
            send(&s, .firstRunCovers(many), now: 105)
            #expect(s.firstRun.covers.count == FirstRunFlow.coverLimit)
        }
        // Flag off: the action changes nothing.
        off {
            var s = newPhone()
            _ = allowed(&s)
            send(&s, .firstRunCovers(albums("cover-x")), now: 104)
            #expect(s.firstRun.covers.isEmpty)
        }
    }

    /// Plan C (CTO OK 19:18 JST 12-18): the small read gives the library albums' covers (one
    /// song per album, its catalog cover) before the pen. The tiles keep today's albums, keys and
    /// places (build 130: the small read gave none and the first read filled them).
    @Test func theSmallSongReadKeepsTheFirstReadsAlbumsKeysAndPlaces() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSmallSongReadKeepsTheFirstReadsAlbumsKeysAndPlaces") }

        let library = (0..<29).flatMap { i in
            (0..<5).map { j in
                Track(id: "s\(i)-\(j)", title: "t\(j)", artist: "artist \(i % 7)", duration: 1, coverID: "cover-\(i)",
                      album: Album(id: "al\(i)", name: "Album \(i)", artist: "artist \(i % 7)"))
            }
        }
        var today = newPhone(), planC = newPhone(), picked: [Int] = []
        on {
            _ = allowed(&today)
            send(&today, .firstRunCovers([]), now: 103.2)
            read(&today, library, now: 104.1)
            _ = allowed(&planC)
            picked = FirstRunAlbum.onePerAlbum(library.map { ($0.album?.name, $0.artist) }, limit: FirstRunFlow.coverLimit)
            let small = picked.map { FirstRunAlbum(cover: library[$0].coverID ?? "", name: library[$0].album?.name, artist: library[$0].artist) }
            send(&planC, .firstRunCovers(small, albums: 29), now: 103.6)
            read(&planC, library, now: 104.1)
        }
        #expect(picked.count == 29)
        #expect(planC.firstRun.covers.count == 29 && today.firstRun.covers.count == 29)
        #expect(Set(planC.firstRun.keys) == Set(today.firstRun.keys) && Set(planC.firstRun.covers) == Set(today.firstRun.covers))
        #expect(close(planC.firstRun.coversAt, 103.6) && close(today.firstRun.coversAt, 104.1))  // known 0.5 s sooner
    }

    /// First run v2 ("absolutely no duplicate"): the same album name and artist is one album, from
    /// the small read and from the songs alike, also when the cover IDs differ.
    @Test func anAlbumIsKeptOnceByItsNameAndArtist() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAlbumIsKeptOnceByItsNameAndArtist") }

        on {
            var s = newPhone()
            _ = allowed(&s)
            send(&s, .firstRunCovers([
                FirstRunAlbum(cover: "lib-1", name: "Blue Train", artist: "John Coltrane"),
                FirstRunAlbum(cover: "lib-1b", name: "Blue Train", artist: "John Coltrane"),
                FirstRunAlbum(cover: "lib-2", name: "Giant Steps", artist: "John Coltrane"),
            ]), now: 104)
            #expect(s.firstRun.covers == ["lib-1", "lib-2"])
            let tracks = [
                Track(id: "s1", title: "s1", artist: "John Coltrane", duration: 10, coverID: "song-1",
                      album: Album(id: "al1", name: "Blue Train")),
                Track(id: "s2", title: "s2", artist: "x", duration: 10, coverID: "song-2",
                      album: Album(id: "al2", name: "Kind of Blue", artist: "Miles Davis")),
            ]
            read(&s, tracks, now: 105)
            #expect(s.firstRun.covers == ["lib-1", "lib-2", "song-2"])
        }
        // The songs first, the small read later with another cover for the same album: the album
        // keeps the cover it had (a tile may already show it), and leads as the small read's.
        on {
            var s = newPhone()
            _ = allowed(&s)
            read(&s, [Track(id: "s1", title: "s1", artist: "John Coltrane", duration: 10, coverID: "song-1",
                            album: Album(id: "al1", name: "Blue Train"))], now: 104)
            send(&s, .firstRunCovers([
                FirstRunAlbum(cover: "lib-2", name: "Giant Steps", artist: "John Coltrane"),
                FirstRunAlbum(cover: "lib-1", name: "Blue Train", artist: "John Coltrane"),
            ]), now: 104.5)
            #expect(s.firstRun.covers == ["lib-2", "song-1"])
        }
    }

    @Test func thePlayHintComesAfterTheExitAsAfterTheBuiltPush() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePlayHintComesAfterTheExitAsAfterTheBuiltPush") }

        var built = newPhone()
        off {
            _ = allowed(&built)
            send(&built, .playlistsRefreshed([focusInfo]), now: 104)
            read(&built, songs, now: 105)
            if built.namesHold > 0 { send(&built, .tick, now: built.namesHold) }
            #expect(built.beatUntil > 0)
            send(&built, .tick, now: built.beatUntil)
            #expect(built.top.screen == .main)
        }
        on {
            var s = newPhone()
            _ = allowed(&s)
            read(&s, songs, now: 105)
            otherParts(&s, now: 105)
            send(&s, .tick, now: 109.45)
            #expect(s.top.screen == .main && built.tourOn && s.tourOn && s.tourRestAt == 109.45)
        }
    }

    @Test func theFadeMoveHasItsLogName() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFadeMoveHasItsLogName") }

        #expect(MoveFrames.name(.fade, forward: true) == "fade")
    }

    // MARK: PR B: the opening and the one-write Hello

    /// A launch that opens Hello plays the opening: Hello's clock starts after it
    /// (`helloOpens`). The flow keeps the opening's time.
    @Test func aLaunchOnHelloPlaysTheOpening() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLaunchOnHelloPlaysTheOpening") }

        on {
            var s = newPhone()
            send(&s, .launch, .restored(token: 1, ok: false), now: 100)
            #expect(s.top.screen == .hello && s.helloAt == 100 && s.firstRun.openingAt == 100 && s.helloOpens)
            send(&s, .select, now: 101)
            send(&s, .authDone(token: s.top.token, ok: true), now: 103)
            #expect(s.firstRun.startAt == 103 && s.firstRun.openingAt == 100)
        }
    }

    /// The first launch ever: Hello waits for the device, then the opening starts with it.
    @Test func theFirstLaunchEverOpensWhenTheDeviceArrives() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFirstLaunchEverOpensWhenTheDeviceArrives") }

        on {
            var s = newPhone()
            s.arrived = false
            send(&s, .launch, now: 10)
            send(&s, .arrived, now: 12.35)
            #expect(s.helloAt == 12.35 && s.firstRun.openingAt == 12.35 && s.helloOpens)
        }
    }

    /// Off: no opening, Hello as built. A Hello that starts later than the opening (a sign-out
    /// back to Hello) does not draw the device again.
    @Test func noOpeningWithTheFlagOffOrOnALaterHello() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noOpeningWithTheFlagOffOrOnALaterHello") }

        off {
            var s = newPhone()
            send(&s, .launch, .restored(token: 1, ok: false), now: 100)
            #expect(s.top.screen == .hello && s.firstRun.openingAt == nil && !s.helloOpens)
        }
        on {
            var s = newPhone()
            send(&s, .launch, .restored(token: 1, ok: false), now: 100)
            s.helloAt = 300
            #expect(s.firstRun.openingAt == 100 && !s.helloOpens)
        }
    }

    /// The frame log line (CTO: frame cost measured): frame steps p50 and p95, the frames a
    /// 60 Hz clock dropped, and the draw time p50 and p95.
    @Test func theFrameLineGivesStepsDropsAndDrawTimes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFrameLineGivesStepsDropsAndDrawTimes") }

        let times = [0, 1, 2, 4, 5].map { Double($0) / 60 }
        let line = FirstRunFrames.line("hello", times: times, draws: [0.001, 0.002, 0.003, 0.004, 0.005],
                                       interval: 1.0 / 60, screenMax: 120, lowPower: false)
        #expect(line == "first run hello: 83 ms, 5 frames, step p50 16.7 ms, p95 33.3 ms, dropped 1, draw p50 3.0 ms, p95 5.0 ms, screen max 120, low power no")
        let one = FirstRunFrames.line("opening", times: [3], draws: [0.002], interval: 1.0 / 60, screenMax: 60, lowPower: true)
        #expect(one == "first run opening: 0 ms, 1 frame, step p50 - ms, p95 - ms, dropped 0, draw p50 2.0 ms, p95 2.0 ms, screen max 60, low power yes")
        #expect(FirstRunFrames.dropped([0, 0.05], interval: 1.0 / 60) == 2)  // a 50 ms step: 2 frames lost
        #expect(FirstRunFrames.percentile([], 0.5) == nil)
    }

    // MARK: The All read at Allow (Jason "1 ok" 16:56 JST 12-18: start the playlist covers at Allow)

    /// The All read's token, from the effects at Allow.
    func allRead(_ fx: [Effect]) -> Int? {
        fx.compactMap { if case .readArtTracks(let token, Playlist.allSongsID) = $0 { token } else { nil } }.first
    }

    let playlistSongs = [
        Track(id: "p1", title: "p1", artist: "v", duration: 10, coverID: "cover-p"),
        Track(id: "q1", title: "q1", artist: "w", duration: 10, coverID: "cover-q"),
        Track(id: "b2", title: "b2", artist: "y", duration: 10, coverID: "cover-b"),  // an album the first read has
    ]

    @Test func theAllReadStartsAtAllow() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theAllReadStartsAtAllow") }

        on {
            var s = newPhone()
            let fx = allowed(&s)
            let token = allRead(fx)
            #expect(token != nil && s.artReads[Playlist.allSongsID] == token)
            #expect(fx.contains(.fetchTracks(token: s.top.token, playlist: s.albumsList)))
        }
        off {
            var s = newPhone()
            #expect(allRead(allowed(&s)) == nil)  // the built setup: the menu reads it, as before
        }
    }

    @Test func theAllReadCoversFollowTheFirstRead() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theAllReadCoversFollowTheFirstRead") }

        on {
            var s = newPhone()
            let token = allRead(allowed(&s)) ?? -1
            read(&s, songs, now: 104.3)
            #expect(s.firstRun.covers == ["cover-a", "cover-b"])
            send(&s, .artTracksRead(token: token, playlist: Playlist.allSongsID, tracks: songs + playlistSongs), now: 105.5)
            #expect(s.firstRun.covers == ["cover-a", "cover-b", "cover-p", "cover-q"])  // once each, after the first read's
            #expect(s.loadedTracks.contains(Playlist.allSongsID) && s.artReads.isEmpty)
            #expect(close(s.firstRun.allAt, 105.5) && !s.firstRun.allFailed)  // for the log line
            // The menu's read-ahead finds the All list read: no second All read.
            send(&s, .playlistsRefreshed([focusInfo]), now: 106)
            send(&s, .tick, now: 116.5)
            #expect(s.top.screen == .main)
            var reads: [Effect] = []
            for t in stride(from: 116.6, to: 118, by: 0.1) { reads += send(&s, .tick, now: t) }
            #expect(!reads.contains { if case .readArtTracks(_, Playlist.allSongsID) = $0 { true } else { false } })
        }
    }

    /// An All read that ends first still leads with no first-read album twice; one that fails, or
    /// that ends after the exit, changes nothing in the flow.
    @Test func aFailedOrLateAllReadChangesNothingElse() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedOrLateAllReadChangesNothingElse") }

        on {
            var s = newPhone()
            let token = allRead(allowed(&s)) ?? -1
            send(&s, .artTracksRead(token: token, playlist: Playlist.allSongsID, tracks: nil), now: 104)
            #expect(close(s.firstRun.allAt, 104) && s.firstRun.allFailed)
            read(&s, songs, now: 105)
            #expect(s.firstRun.covers == ["cover-a", "cover-b"] && s.firstRun.failedAt == nil)
            #expect(close(s.firstRun.allSetAt, 115) && close(s.firstRun.exitAt, 116.5))  // the playlists are not in
            // An All read that answers before the first read: the first read's albums still lead.
            var early = newPhone()
            let earlyToken = allRead(allowed(&early)) ?? -1
            send(&early, .artTracksRead(token: earlyToken, playlist: Playlist.allSongsID, tracks: playlistSongs), now: 104)
            #expect(early.firstRun.covers == ["cover-p", "cover-q", "cover-b"])
            read(&early, songs, now: 105)
            #expect(early.firstRun.covers == ["cover-a", "cover-b", "cover-p", "cover-q"])
            // Codex P2 on #1033: the same album with another cover ID in the first read keeps the
            // cover the All read gave (a tile may already show it), so it never shows twice.
            var other = newPhone()
            let otherToken = allRead(allowed(&other)) ?? -1
            let album = Album(id: "b", name: "B", artist: "y")
            var allB = playlistSongs, firstB = songs
            allB[2].coverID = "cover-b-all"
            allB[2].album = album
            firstB[2].album = album
            send(&other, .artTracksRead(token: otherToken, playlist: Playlist.allSongsID, tracks: allB), now: 104)
            read(&other, firstB, now: 105)
            #expect(other.firstRun.covers == ["cover-a", "cover-b-all", "cover-p", "cover-q"])
            var late = newPhone()
            let lateToken = allRead(allowed(&late)) ?? -1
            read(&late, songs, now: 105)
            send(&late, .tick, now: 116.5)
            #expect(late.firstRun.exited)
            send(&late, .artTracksRead(token: lateToken, playlist: Playlist.allSongsID, tracks: playlistSongs), now: 117)
            #expect(late.firstRun.covers == ["cover-a", "cover-b"] && late.loadedTracks.contains(Playlist.allSongsID))
        }
    }
}

/// Set 139 fault 1 (CTO OK 12-19): at the exit the flow still draws its covers until its fade ends
/// (`doneAt`, exit + 2.15 s). Jason's 139 log: once the loader let them go at `exited`, the NSCache
/// dropped them and they loaded again from disk ~1700 times a second ("0 of them wanted").
@Test func theFlowHoldsItsCoversUntilItsFadeEnds() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFlowHoldsItsCoversUntilItsFadeEnds") }

    var flow = FirstRunFlow(startAt: 100)
    #expect(flow.holdsCovers(at: 101))  // the flow runs
    flow.libraryAt = 101; flow.playlistsAt = 101; flow.allAt = 101; flow.menuCoversAt = 101
    let exitAt = 100 + FirstRunFlow.setMin + FirstRunFlow.doorsAfter
    #expect(flow.exitAt == exitAt)
    flow.exited = true
    #expect(flow.holdsCovers(at: exitAt))
    #expect(flow.holdsCovers(at: exitAt + 2.1))  // still drawn: the fade runs
    #expect(!flow.holdsCovers(at: exitAt + FirstRunFlow.exit))  // the fade ended
    #expect(!FirstRunFlow().holdsCovers(at: 101))  // no flow
}
