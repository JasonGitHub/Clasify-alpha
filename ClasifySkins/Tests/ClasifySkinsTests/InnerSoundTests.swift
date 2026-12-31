import ClasifyCore
import Synchronization
import Testing

@testable import ClasifySkins

/// #1240 (Designer 2's call 12-23, under Jason's word for today: the album screen sounds as the
/// front's Cover Flow; brief #1228): the click sounds and haptic taps that each action of the
/// album screen (an iPhone on its side, the Duo's inner display) makes, through a real `Store`,
/// as the phone runs it:
/// - the skin's click for a press (`PocketSkin.clicksOnInput`, as `input` asks it);
/// - the phone's tap before the store (`HapticFeel.inputEvent`, as `PhoneModel.send` asks it);
/// - a click and a tap for each `onFlowTick` (an album a finger brings to the middle) and each
///   `onWheelStep` the store sends (counted, not inferred: Codex on #899).
/// With the Clicker on and Haptics at Light (the defaults). A lift's glide ticks later, in the
/// store's own task: `InnerFlowSoundTests` in Core. The Simulator walk checks the same counts on
/// a real turned phone (`SimWalk`, "side sound" steps).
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
            // As `PhoneHaptics.flowTick` and `step`: the click with the Clicker on, the tap at Light.
            store.onFlowTick = { [unowned self] in step() }
            store.onWheelStep = { [unowned self] in step() }
            // CLA-455, as `PhoneModel.holdChanged`: one click by the Clicker, one press tap by Haptics.
            store.onHoldChange = { [unowned self] in
                if store.state.clicker { sound.clicks += 1 }
                if HapticFeel.feel(.press, at: store.state.haptics) != nil { sound.taps += 1 }
            }
        }

        private func step() {
            if store.state.clicker { sound.clicks += 1 }
            if HapticFeel.feel(.tick, at: store.state.haptics) != nil { sound.taps += 1 }
        }

        var state: AppState { store.state }

        /// A finger's actions, 16 ms apart, and then `after` seconds more: the sounds they made.
        func finger(_ actions: [Action], after: Double = 0) -> Sound {
            let before = sound
            for action in actions {
                if PocketSkin.clicksOnInput(action, in: store.state, at: clock.now) { sound.clicks += 1 }
                if let event = HapticFeel.inputEvent(action, in: store.state, at: clock.now),
                   HapticFeel.feel(event, at: store.state.haptics) != nil {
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

    @Test func aStripDragClicksAndTapsOncePerAlbumThatComesToTheMiddle() {
        let p = phone()
        let drag = p.finger([0.0, -0.5, -1, -1.5, -2].map { Action.flowDrag(travel: $0) })
        #expect(drag == Sound(clicks: 2, taps: 2))  // albums 5 and 6
        #expect(p.state.innerIndex == 6)
        #expect(p.finger(.flowLift(velocity: 0)) == Sound())  // it rests where it is: nothing more
        #expect(p.finger([0.0, -0.3, 0].map { Action.flowDrag(travel: $0) }) == Sound())  // no album changes
    }

    @Test func aTapOnASideCoverClicksAndTapsOnce() {
        let p = phone(outerRow: 0)
        #expect(p.finger(.flowTap(index: 7)) == Sound(clicks: 1, taps: 1))  // three albums away: still one
        #expect(p.state.inner.middle == p.state.coverFlowAlbums[7].id)
        // The outer screen's row no longer counts (it clicked twice when it was the tapped index).
        let same = phone(outerRow: 6)
        #expect(same.finger(.flowTap(index: 6)) == Sound(clicks: 1, taps: 1))
    }

    @Test func aTapOnTheMiddleCoverOpensItWithOnePress() {
        for row in [0, 4] {
            let p = phone(outerRow: row)
            #expect(p.finger(.flowTap(index: 4)) == Sound(clicks: 1, taps: 1), "outer row \(row)")
            #expect(p.state.inner.open)
        }
    }

    /// Codex on #1238: during a glide, a tap on the album in the middle now opens it: one press.
    @Test func aTapOnTheAlbumInTheMiddleDuringAGlideIsOnePress() {
        let p = phone()
        _ = p.finger(.flowTap(index: 8))
        let middle = p.state.innerMiddle(at: p.clock.now)
        #expect(middle < 8)
        #expect(p.finger(.flowTap(index: middle)) == Sound(clicks: 1, taps: 1))
        #expect(p.state.inner.open)
    }

    @Test func aTapBesideThePageClosesWithOnePress() {
        let p = openAlbum()
        #expect(p.finger(.albumClose) == Sound(clicks: 1, taps: 1))
        #expect(!p.state.inner.open)
    }

    /// #1229 (in the CTO's set): the page's finger moves and its lift do not click.
    @Test func aSwipeThatClosesThePageMakesNoSound() {
        let p = openAlbum()
        let swipe = p.finger(stride(from: 0.9, through: 0.2, by: -0.1).map { Action.pageDrag(progress: $0) }
                             + [Action.pageLift(velocity: -2)], after: 1)
        #expect(swipe == Sound())
        #expect(!p.state.inner.open)
    }

    @Test func aSongRowIsOnePress() {
        let p = openAlbum()
        #expect(p.finger(.songTap(row: 0)) == Sound(clicks: 1, taps: 1))
        #expect(p.state.current != nil && p.state.innerBar == p.state.current)
    }

    @Test func theBarKeysAndTheBarSongAreOnePressEach() {
        let p = phone()
        #expect(p.state.current == nil && InnerBar.keys(p.state)[1] == .barPlay)
        #expect(p.finger(.barPlay) == Sound(clicks: 1, taps: 1))  // nothing played yet: Play starts the bar's song
        #expect(p.state.current != nil)
        for key in InnerBar.keys(p.state) {
            #expect(p.finger(key) == Sound(clicks: 1, taps: 1), "\(key)")
        }
        // The bar's song brings its album back from three albums away: still one press.
        _ = p.finger([.flowTap(index: 7)], after: 2)
        #expect(p.finger([.barSongTap], after: 2) == Sound(clicks: 1, taps: 1))
        #expect(p.state.innerIndex == 4)
    }

    /// #1283 (Jason 04:14 JST 12-24, build 179): a drag on the bar's progress line moves in the
    /// song with no click and no tap, on each move and at the lift. A tap on the line with no
    /// move is the bar's song: one press (`InnerLineFinger.lift`).
    @Test func aDragOnTheProgressLineMakesNoSound() {
        let p = phone()
        _ = p.finger([.barPlay], after: 1)
        #expect(p.state.innerLineCanDrag)
        let drag = p.finger([0.05, 0.1, 0.15, 0.2].map { Action.lineDrag(fraction: $0) } + [.lineLift])
        #expect(drag == Sound())
        #expect(p.state.inner.line == nil)  // the fake player never answers the load: no seek here (Core tests)
        #expect(p.finger([.lineDrag(fraction: 0.1), .lineCancel]) == Sound())
        #expect(p.finger(.barSongTap) == Sound(clicks: 1, taps: 1))
    }

    @Test func shuffleAndRepeatClickOnceWithTheLightIconTap() {
        let p = openAlbum()
        let shuffle = p.state.shuffle, repeatMode = p.state.repeatMode
        #expect(p.finger(.toggleShuffle) == Sound(clicks: 1, taps: 1))
        #expect(p.finger(.cycleRepeat) == Sound(clicks: 1, taps: 1))
        #expect(p.state.shuffle != shuffle && p.state.repeatMode != repeatMode)
    }

    /// The Clicker setting off: no click anywhere; the taps stay (the Haptics setting sets them).
    @Test func theClickerOffLeavesOnlyTheTaps() {
        var s = InnerHostSnapshotTests.wide()
        s.clicker = false
        let p = Phone(s)
        p.clock.wait(5)
        #expect(p.finger(.flowTap(index: 5)) == Sound(clicks: 0, taps: 1))
        #expect(p.finger(.barPlay) == Sound(clicks: 0, taps: 1))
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
