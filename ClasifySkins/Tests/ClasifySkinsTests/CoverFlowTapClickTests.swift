import ClasifyCore
import Testing

@testable import ClasifySkins

/// CLA-336 (Jason 15:24 JST 12-15, build 96: "clicking on Cover Flow triggers two taps?"): one
/// click for one album passed. A Cover Flow tap clicks in the skin (`PocketSkin.clicks`), and a
/// step that moves the middle cover clicks in the store (`Store.onFlowTick`, when `sel` changes
/// on Cover Flow). His recording: every tap on a side cover gave two clicks, 45-75 ms apart.
extension PocketSnapshotTests {
    /// The clicks one finger tap makes, as the phone runs it, through a real `Store`: the drag's
    /// down and lift (no move), then the tap. The skin's click (`PocketSkin.clicks(_:sel:)`, as
    /// `input` asks it) plus each `onFlowTick` the store sends (Codex on #899: count the store's
    /// ticks, do not infer them).
    func clicksOfTap(on index: Int, _ state: AppState) -> (clicks: Int, state: AppState) {
        let store = Store(player: TapFakePlayer(), library: TapFakeLibrary(), state: state,
                          env: Dependencies(now: { 100 }, random: { _ in 0 }), platform: .phone)
        var ticks = 0
        store.onFlowTick = { ticks += 1 }
        store.send(.flowDrag(travel: 0))
        store.send(.flowLift(velocity: 0))
        let tap = Action.flowTap(index: index)
        let skin = PocketSkin.clicks(tap, sel: store.state.top.sel) ? 1 : 0
        store.send(tap)
        return (skin + ticks, store.state)
    }

    @Test func aTapOnASideCoverClicksOnce() {
        let (s, _) = swipeLibrary()
        #expect(s.top.sel == 5)
        let tap = clicksOfTap(on: 6, s)
        #expect(tap.clicks == 1)
        #expect(tap.state.top.sel == 6)
    }

    /// The middle cover opens the song panel: one click, as a press.
    @Test func aTapOnTheMiddleCoverClicksOnceAsAPress() {
        let (s, _) = swipeLibrary()
        let tap = clicksOfTap(on: 5, s)
        #expect(tap.clicks == 1)
        guard case .albumPanel = tap.state.top.screen else { Issue.record("the middle tap opens the panel"); return }
    }
}

/// A player that does nothing: these taps play nothing.
@MainActor private final class TapFakePlayer: Player {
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
@MainActor private final class TapFakeLibrary: Library {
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
