import Testing
@testable import ClasifyCore

/// Cover reload loop, plan 2 fix 1 (build 152 log, 10:32:15 and 10:32:31: "not held: main art now
/// 7" and "17" on the main menu). The loader sets the covers it holds only at the 250 ms beat, and
/// holds the main menu's covers only on a half screen. On a pop to the main menu the panel asks for
/// its 8 large covers in the same frame, so they loaded "not held" and were pushed out of the cache.
/// The store now says when the covers to hold change, so the phone refreshes them in the same turn.
@MainActor struct CoversShiftTests {
    static func onSettings() -> AppState {
        var s = mainMenu()
        s.stack.append(Frame(screen: .settings))
        return s
    }

    @Test func aMoveBetweenAHalfScreenAndAnotherShifts() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aMoveBetweenAHalfScreenAndAnotherShifts") }

        let main = mainMenu(), settings = Self.onSettings()
        #expect(main.isHalf(main.top.screen) && !settings.isHalf(settings.top.screen))
        #expect(Store.coversShift(from: settings, to: main))  // the pop to the main menu
        #expect(Store.coversShift(from: main, to: settings))  // the push off it
        #expect(!Store.coversShift(from: main, to: main))
    }

    @Test func aNewCoverSetShifts() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aNewCoverSetShifts") }

        let before = mainMenu()
        var after = before
        after.mainArt = [Track(id: "x", title: "x", artist: "a", duration: 1, coverID: "c", largeCoverID: "L")]
        #expect(Store.coversShift(from: before, to: after))
        var next = before
        next.nextArt = after.mainArt
        #expect(Store.coversShift(from: before, to: next))
    }

    /// Plan 3 PR 3: a new playing song shifts too, so Now Playing's new covers are held (and may
    /// load) in the turn it asks for them, not at the next beat.
    @Test func aNewPlayingSongShifts() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aNewPlayingSongShifts") }

        var before = mainMenu()
        before.current = TrackRef(playlist: Playlist.likedSongsID, track: "a")
        var after = before
        after.current = TrackRef(playlist: Playlist.likedSongsID, track: "b")
        #expect(Store.coversShift(from: before, to: after))
        #expect(!Store.coversShift(from: before, to: before))
    }

    /// The pop itself: one call, in the turn of the press, before any beat.
    @Test func aPopToTheMainMenuCallsTheHookOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPopToTheMainMenuCallsTheHookOnce") }

        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: Self.onSettings(),
                          env: Dependencies(now: { 200 }, random: { _ in 0 }), platform: .phone)
        var shifts = 0
        store.onCoversShift = { shifts += 1 }
        store.send(.menu)
        #expect(store.state.top.screen == .main)
        #expect(shifts == 1)
    }
}
