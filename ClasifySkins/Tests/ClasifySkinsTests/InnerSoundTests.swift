import ClasifyCore
import Synchronization
import Testing

@testable import ClasifySkins

/// #1228 sound checks (Jason OK 15:41 JST 12-23): the click sounds and haptic taps that each
/// action of the album screen (an iPhone on its side, the Duo's inner display) makes, through a
/// real `Store`, as the phone runs it:
/// - the skin's click for a press (`PocketSkin.clicksOnInput`, as `input` asks it);
/// - the phone's tap before the store (`HapticFeel.inputEvent`, as `PhoneModel.send` asks it);
/// - a click and a tap for each `onFlowTick` (a cover a finger brings to the middle) and each
///   `onWheelStep` the store sends (counted, not inferred: Codex on #899).
///
/// These pin TODAY's counts, with the Clicker on and Haptics at Light (the defaults). Where a
/// count is not the front screen's rule (a finger move never clicks; one click and tap per cover
/// that reaches the middle; a press clicks once), the line says "differs Dn": the PR lists them
/// for the CTO, and a fix changes that number on purpose. The Simulator walk checks the same
/// counts on a real turned phone (`SimWalk`, "side sound" steps).
@Suite @MainActor struct InnerSoundTests {
    struct Sound: Equatable, CustomStringConvertible {
        var clicks = 0, taps = 0
        var description: String { "\(clicks) clicks, \(taps) taps" }
    }

    /// The store's clock. Locked: the store reads it through a `@Sendable` closure.
    final class Clock: Sendable {
        let time = Mutex(100.0)
        var now: Double { time.withLock { $0 } }
        func wait(_ seconds: Double) { time.withLock { $0 += seconds } }
    }

    /// One phone: the store, its clock and the sounds so far.
    @MainActor final class Phone {
        let clock = Clock()
        let store: Store
        private(set) var sound = Sound()

        init(_ state: AppState) {
            let clock = self.clock
            var env = Dependencies(now: { clock.now }, random: { _ in 0 })
            env.sleep = { clock.wait($0) }
            store = Store(player: SoundFakePlayer(), library: SoundFakeLibrary(), state: state, env: env, platform: .phone)
            store.onFlowTick = { [unowned self] in sound.clicks += 1; sound.taps += 1 }
            store.onWheelStep = { [unowned self] in sound.clicks += 1; sound.taps += 1 }
        }

        var state: AppState { store.state }

        /// A finger's actions, 16 ms apart, and then `after` seconds more: the sounds they made.
        func finger(_ actions: [Action], after: Double = 0) -> Sound {
            let before = sound
            for action in actions {
                if PocketSkin.clicksOnInput(action, in: store.state) { sound.clicks += 1 }
                if let event = HapticFeel.inputEvent(action), HapticFeel.feel(event, at: store.state.haptics) != nil {
                    sound.taps += 1
                }
                store.send(action)
                clock.wait(0.016)
            }
            clock.wait(after)
            return Sound(clicks: sound.clicks - before.clicks, taps: sound.taps - before.taps)
        }

        func finger(_ action: Action) -> Sound { finger([action]) }
    }

    /// The album screen with 9 albums, album 4 in the middle, the outer screen on the main menu
    /// at row `outerRow`.
    func phone(outerRow: Int = 0) -> Phone {
        var s = InnerHostSnapshotTests.wide()
        s.stack[s.stack.count - 1].sel = outerRow
        #expect(s.innerShows && s.innerIndex == 4 && s.clicker && s.haptics == .light && s.top.screen == .main)
        let p = Phone(s)
        p.clock.wait(5)  // `wide()` taps album 4 to the middle at 100 s: its glide comes to rest
        return p
    }

    /// The same, with album 4 open.
    func openAlbum() -> Phone {
        let p = phone(outerRow: 4)
        _ = p.finger([.flowTap(index: 4)], after: 1)
        #expect(p.state.inner.open)
        return p
    }

    @Test func aStripDragAndItsLiftMakeNoSoundToday() {
        let p = phone()
        let drag = p.finger([0.0, -0.5, -1, -1.5, -2].map { Action.flowDrag(travel: $0) })
        #expect(drag == Sound())  // a finger move never clicks (rule kept)
        #expect(p.state.innerIndex == 6)
        let lift = p.finger([.flowLift(velocity: 0)], after: 2)
        #expect(lift == Sound())
        // Differs D1: two covers came to the middle. The front's rule: one click and tap each.
        #expect(drag.clicks + lift.clicks == 0)
    }

    @Test func aCoastMakesNoSoundToday() {
        let p = phone()
        _ = p.finger([.flowDrag(travel: 0), .flowDrag(travel: -0.3)])
        let coast = p.finger([.flowLift(velocity: 6)], after: 3)
        #expect(p.state.innerIndex > 5)
        #expect(coast == Sound())  // differs D1: each cover that glides to the middle, one click and tap
    }

    @Test func aTapOnASideCoverClicksOnlyWhenItIsTheOuterScreensRow() {
        let p = phone(outerRow: 0)
        #expect(p.finger(.flowTap(index: 5)) == Sound())  // differs D2: rule 1 click, 1 tap
        #expect(p.state.inner.middle == p.state.coverFlowAlbums[5].id)
        // The skin compares the tap with the OUTER screen's row (`top.sel`): the same tap clicks
        // when that row is 6.
        let same = phone(outerRow: 6)
        #expect(same.finger(.flowTap(index: 6)) == Sound(clicks: 1, taps: 0))
    }

    @Test func aTapOnTheMiddleCoverOpensItAndClicksOnlyWhenItIsTheOuterScreensRow() {
        let p = phone(outerRow: 0)
        #expect(p.finger(.flowTap(index: 4)) == Sound())  // differs D3: a press clicks once
        #expect(p.state.inner.open)
        let same = phone(outerRow: 4)
        #expect(same.finger(.flowTap(index: 4)) == Sound(clicks: 1, taps: 0))  // D4: no press tap
    }

    @Test func aTapBesideThePageClosesWithOneClick() {
        let p = openAlbum()
        #expect(p.finger(.albumClose) == Sound(clicks: 1, taps: 0))  // D4: no press tap
        #expect(!p.state.inner.open)
    }

    /// #1229 (in the CTO's set): the page's finger moves and its lift do not click.
    @Test func aSwipeThatClosesThePageMakesNoSound() {
        let p = openAlbum()
        let swipe = p.finger(stride(from: 0.9, through: 0.2, by: -0.1).map { Action.pageDrag(progress: $0) } + [Action.pageLift(velocity: -2)],
                             after: 1)
        #expect(swipe == Sound())
        #expect(!p.state.inner.open)
    }

    @Test func aSongRowClicksOnce() {
        let p = openAlbum()
        #expect(p.finger(.songTap(row: 0)) == Sound(clicks: 1, taps: 0))  // D4: no press tap
        #expect(p.state.current != nil && p.state.innerBar == p.state.current)
    }

    @Test func theBarKeysClickOnce() {
        let p = phone()
        #expect(p.state.current == nil && InnerBar.keys(p.state)[1] == .barPlay)
        #expect(p.finger(.barPlay) == Sound(clicks: 1, taps: 0))  // nothing played yet: Play starts the bar's song
        #expect(p.state.current != nil)
        for key in InnerBar.keys(p.state) {
            #expect(p.finger(key) == Sound(clicks: 1, taps: 0), "\(key)")  // D4: no press tap
        }
        #expect(p.finger(.barSongTap) == Sound(clicks: 1, taps: 0))  // D4: no press tap
    }

    @Test func shuffleAndRepeatClickOnceWithTheLightIconTap() {
        let p = openAlbum()
        let shuffle = p.state.shuffle, repeatMode = p.state.repeatMode
        #expect(p.finger(.toggleShuffle) == Sound(clicks: 1, taps: 1))
        #expect(p.finger(.cycleRepeat) == Sound(clicks: 1, taps: 1))
        #expect(p.state.shuffle != shuffle && p.state.repeatMode != repeatMode)
    }

    /// The Clicker setting off: no click anywhere; the taps stay.
    @Test func theClickerOffLeavesOnlyTheTaps() {
        var s = InnerHostSnapshotTests.wide()
        s.clicker = false
        let p = Phone(s)
        p.clock.wait(5)
        #expect(p.finger(.barPlay) == Sound())
        #expect(p.finger(.toggleShuffle) == Sound(clicks: 0, taps: 1))
    }
}

/// A player that does nothing: the songs only need to start in the state.
@MainActor private final class SoundFakePlayer: Player {
    func load(trackID: String, context: String?, autoplay: Bool, generation: Int) {}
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

/// A library that answers nothing: the state already holds the albums.
@MainActor private final class SoundFakeLibrary: Library {
    var words: LibraryWords { .appleMusic }
    var onProgress: (@MainActor (_ playlist: String, _ done: Int, _ total: Int, _ albums: Int) -> Void)?
    func playlists() async -> [Playlist]? { nil }
    func tracks(of playlist: String) async -> [Track]? { nil }
    func rereadPlaylists() async -> [Playlist]? { nil }
    func reread(_ playlist: String) async -> [Track]? { nil }
    func track(_ id: String) async -> Track? { nil }
    func prefetch() async -> LibraryCount { LibraryCount(playlists: nil, songs: nil) }
    func logIn(page: String?) async -> LoginResult { .failed }
    func cancelLogIn() async {}
    func restoreSession() async -> LoginResult { .failed }
    func logOut() {}
}
