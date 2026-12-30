import Testing
@testable import ClasifyCore

/// CLA-438 way C: the app opens, the last run's song shows, and the player gets it ready before
/// Play is pressed.
@Suite @MainActor struct OpenPrepareTests {
    typealias Song = OpenPrepare.Song
    let song = Song(track: "a1", list: "p.1")

    /// A slow prepare that the test ends by hand, as Apple's takes 5.8 s on mobile data.
    final class SlowPrepare {
        var runs = 0
        var live: (@MainActor () -> Bool)?
        private var ends: CheckedContinuation<Bool, Never>?
        func run(_ live: @escaping @MainActor () -> Bool) async -> Bool {
            runs += 1
            self.live = live
            return await withCheckedContinuation { ends = $0 }
        }
        func started() async { while ends == nil { await Task.yield() } }
        func end(_ ok: Bool) { ends?.resume(returning: ok); ends = nil }
    }

    /// The hold and its log, begun for `song`.
    func begun() async -> (OpenPrepare, SlowPrepare, PlayLog) {
        let log = PlayLog(), slow = SlowPrepare()
        log.start()
        let open = OpenPrepare(log: log)
        open.begin(song, blocked: nil) { await slow.run($0) }
        await slow.started()
        return (open, slow, log)
    }
    func ready(_ open: OpenPrepare) async { while open.readyMs == nil { await Task.yield() } }

    @Test func playUsesASongThatIsReady() async throws {
        let (open, slow, log) = await begun()
        slow.end(true)
        await ready(open)
        let wait = try #require(open.claim(song) { true })
        #expect(await wait())
        #expect(slow.runs == 1 && open.used == "ready" && !open.isHeld)
        #expect(log.text.contains("open prepare: used, ready "))
        #expect(open.claim(song) { true } == nil)  // the next load is a normal one
    }

    @Test func playDuringThePrepareWaitsForItWithNoSecondOne() async throws {
        let (open, slow, log) = await begun()
        let wait = try #require(open.claim(song) { true })
        async let usable = wait()
        await Task.yield()
        slow.end(true)
        #expect(await usable)
        #expect(slow.runs == 1 && open.used == "joined" && log.text.contains("open prepare: used, Play waited "))
    }

    @Test func aFailedOrLostPrepareLoadsAsAlways() async throws {
        let (open, slow, log) = await begun()
        let wait = try #require(open.claim(song) { true })
        slow.end(false)
        #expect(await wait() == false)
        #expect(log.text.contains("open prepare: not used, it failed"))
        // Failed before the press: Play finds nothing.
        let (early, slow2, _) = await begun()
        slow2.end(false)
        while early.isHeld { await Task.yield() }
        #expect(early.claim(song) { true } == nil)
        // Ready, but the player no longer holds it at the press.
        let (lost, slow3, log3) = await begun()
        slow3.end(true)
        await ready(lost)
        let gone = try #require(lost.claim(song) { false })
        #expect(await gone() == false)
        #expect(log3.text.contains("open prepare: not used, not ready any more"))
    }

    /// The old work may not touch the player's queue after a pick, a stop or a second load.
    @Test func anotherSongOrAStopEndsTheHold() async throws {
        let (open, slow, log) = await begun()
        #expect(slow.live?() == true)
        #expect(open.claim(Song(track: "b2", list: "p.1")) { true } == nil)
        #expect(slow.live?() == false && log.text.contains("open prepare: not used, another song"))
        slow.end(true)
        let (stopped, slow2, _) = await begun()
        #expect(stopped.drop() && slow2.live?() == false && !stopped.drop())
        slow2.end(true)
        // The same song from another list has another queue.
        let (other, slow3, _) = await begun()
        #expect(other.claim(Song(track: "a1", list: nil)) { true } == nil)
        slow3.end(true)
        // A pick while Play waits for the prepare: the first load gets no.
        let (twice, slow4, _) = await begun()
        let first = try #require(twice.claim(song) { true })
        #expect(twice.claim(Song(track: "b2", list: "p.1")) { true } == nil && slow4.live?() == false)
        slow4.end(true)
        #expect(await first() == false)
    }

    @Test func itRunsOnceAndSaysWhyNot() {
        for block in [OpenPrepare.Block.switchOff, .notInFront, .otherSound, .offline, .loaded] {
            let log = PlayLog()
            log.start()
            let open = OpenPrepare(log: log)
            open.begin(song, blocked: block) { _ in Issue.record("it ran"); return true }
            #expect(!open.isHeld && log.text.hasSuffix("open prepare: skipped, \(block.rawValue)"))
            open.begin(song, blocked: nil) { _ in Issue.record("it ran again"); return true }
            #expect(!open.isHeld && log.text.hasSuffix("skipped, tried before"))
        }
    }

    @Test func theTestSwitchGivesBothSides() {
        #expect((0..<60).filter(OpenPrepare.on(atSecond:)).count == 30)
    }

    /// The player starts the song by itself: silence again. A Play on the lock screen: it goes on.
    @Test func aStartFromOutsideIsPausedOnlyRightAfterThePrepare() {
        #expect(OpenPrepare.outside(msSinceReady: 2900) == .pause)
        #expect(OpenPrepare.outside(msSinceReady: 3100) == .adopt)
    }
}

/// CLA-438: when the store asks the player for it.
@Suite struct OpenPrepareReducerTests {
    /// The iPhone, signed in on the main menu, with the last run's song waiting at 20 s.
    func waiting() -> AppState {
        var s = mainMenu()
        s.platform = .phone
        s.service = .appleMusic
        s.resumeWaiting = ResumeSpot(service: .appleMusic, list: "focus", track: "f2", t: 20)
        send(&s, .tick)
        return s
    }
    let read = Action.resumeRead(list: "focus", track: "f2", tracks: focus.tracks)
    func asks(_ fx: [Effect]) -> [Effect] {
        fx.filter { switch $0 { case .prepareAtOpen, .load, .loadAt, .resume: true; default: false } }
    }

    @Test func theSongThatShowsAtTheOpenIsPreparedAndDoesNotPlay() {
        var s = waiting()
        let fx = send(&s, read)
        #expect(asks(fx) == [.prepareAtOpen(trackID: "f2", context: "focus", at: 20)])
        #expect(!s.isPlaying && s.resumePick != nil && !s.loadPending)
        // Once: what follows without a Play asks nothing.
        #expect(asks(send(&s, .tick, .activated, .appInactive, .appActive, .wheel(1), .wheel(-1))).isEmpty)
        // Play loads it as before: the player knows that it holds it.
        #expect(asks(send(&s, .play)) == [.loadAt(trackID: "f2", context: "focus", at: 20, generation: s.playGen)])
    }

    @Test func itIsNotAskedWhenPlayCameFirstOrOfflineOrOnTheMac() {
        var early = waiting()
        send(&early, .play)
        #expect(!asks(send(&early, read)).contains { if case .prepareAtOpen = $0 { true } else { false } })
        #expect(early.isPlaying)
        var offline = waiting()
        send(&offline, .offline(true))
        #expect(asks(send(&offline, read)).isEmpty)
        var mac = waiting()
        mac.platform = .mac
        #expect(asks(send(&mac, read)).isEmpty)
    }
}

/// CLA-438: the store passes it on to the active service's player only.
@MainActor @Test func theActivePlayerGetsThePrepare() {
    final class Engine: Player {
        var prepared: [String] = []
        func load(trackID: String, context: String?, autoplay: Bool, generation: Int) {}
        func prepareAtOpen(trackID: String, context: String?, at: Double?) { prepared.append(trackID) }
        func pause() {}
        func resume() {}
        func stop() {}
        func next(generation: Int) {}
        func prev(generation: Int) {}
        func setShuffle(_ on: Bool) {}
        func setRepeat(_ mode: RepeatMode) {}
        func seek(to seconds: Double, generation: Int) {}
        func setVolume(_ percent: Int) {}
    }
    let spotify = Engine(), apple = Engine()
    ServicePlayer(spotify: spotify, appleMusic: apple, service: .appleMusic).prepareAtOpen(trackID: "f2", context: nil, at: nil)
    #expect(apple.prepared == ["f2"] && spotify.prepared.isEmpty)
}
