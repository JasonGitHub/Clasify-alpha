import Testing
@testable import ClasifyCore

/// CLA-331: the last song, its list and its place are saved as IDs and whole seconds.
@Test func aResumeSpotSavesIDsAndWholeSecondsAndLoadsBack() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aResumeSpotSavesIDsAndWholeSecondsAndLoadsBack") }

    let store = FakeSettings()
    let spot = ResumeSpot(service: .appleMusic, list: "p.1", track: "i.9", t: 83.7)
    ResumeSpot.save(spot, to: store)
    #expect(store.values == ["resume.service": "Apple Music", "resume.list": "p.1", "resume.track": "i.9", "resume.t": "83"])
    #expect(ResumeSpot(from: store) == ResumeSpot(service: .appleMusic, list: "p.1", track: "i.9", t: 83))
    ResumeSpot.save(nil, to: store)
    #expect(store.values.isEmpty && ResumeSpot(from: store) == nil)
}

@Test func aResumeSpotWithAMissingOrUnknownPartLoadsAsNone() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aResumeSpotWithAMissingOrUnknownPartLoadsAsNone") }

    let store = FakeSettings()
    store.values = ["resume.service": "Apple Music", "resume.list": "p.1", "resume.track": "i.9", "resume.t": "12"]
    #expect(ResumeSpot(from: store) != nil)
    for key in ["resume.service", "resume.list", "resume.track", "resume.t"] {
        let broken = FakeSettings()
        broken.values = store.values
        broken.values[key] = nil
        #expect(ResumeSpot(from: broken) == nil)
    }
    store.values["resume.service"] = "Tape"
    #expect(ResumeSpot(from: store) == nil)
    store.values["resume.service"] = "Spotify"; store.values["resume.t"] = "soon"
    #expect(ResumeSpot(from: store) == nil)
}

/// Codex on #892: a song with no list of ours (`.adopted` with no list keeps "") comes back too.
@Test func aResumeSpotWithNoListLoadsBack() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aResumeSpotWithNoListLoadsBack") }

    let store = FakeSettings()
    let spot = ResumeSpot(service: .spotify, list: "", track: "spotify:track:x", t: 7)
    ResumeSpot.save(spot, to: store)
    #expect(ResumeSpot(from: store) == spot)
}

/// The write rule: another song at once, the place of a playing song at most once per 15 s,
/// a paused place at once, and a quit or the app leaving the front at once.
@Test func theResumeSpotIsWrittenOnASongChangeAPauseAndEvery15SecondsOfPlay() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theResumeSpotIsWrittenOnASongChangeAPauseAndEvery15SecondsOfPlay") }

    func at(_ t: Double, _ track: String = "a") -> ResumeSpot { ResumeSpot(service: .spotify, list: "L", track: track, t: t) }
    // Another song: written.
    #expect(ResumeSpot.write(before: at(40), after: at(0, "b"), written: at(30), playing: true) == .spot(at(0, "b")))
    // The first song of a run: written, also over a spot from the last run.
    #expect(ResumeSpot.write(before: nil, after: at(0), written: at(99, "old"), playing: true) == .spot(at(0)))
    // No song before and after: a spot from the last run stays.
    #expect(ResumeSpot.write(before: nil, after: nil, written: at(99, "old"), playing: false) == nil)
    // A stop, a sign out or a service switch: removed.
    #expect(ResumeSpot.write(before: at(40), after: nil, written: at(30), playing: false) == .remove)
    // Playing: not each tick, but once the place is 15 s from the written one.
    #expect(ResumeSpot.write(before: at(43), after: at(44), written: at(30), playing: true) == nil)
    #expect(ResumeSpot.write(before: at(44), after: at(45), written: at(30), playing: true) == .spot(at(45)))
    // A pause, or a scrub while paused: written at once.
    #expect(ResumeSpot.write(before: at(33), after: at(33), written: at(30), playing: false) == .spot(at(33)))
    #expect(ResumeSpot.write(before: at(33), after: at(70), written: at(33), playing: false) == .spot(at(70)))
    // A quit or the app leaving the front: written at once, also while playing.
    #expect(ResumeSpot.write(before: at(33), after: at(33), written: at(30), playing: true, now: true) == .spot(at(33)))
    // Nothing new: no write.
    #expect(ResumeSpot.write(before: at(33), after: at(33), written: at(33), playing: false, now: true) == nil)
}

/// The Store writes the spot in the same `send`, so a kill right after a quit or the app
/// leaving the front finds it saved (CTO on the CLA-331 plan).
@MainActor @Test func theStoreSavesTheSongOnScreenAndItsPlaceAsItChanges() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStoreSavesTheSongOnScreenAndItsPlaceAsItChanges") }

    let saved = FakeSettings()
    let state = playing()  // Focus track 0, playing
    let store = Store(player: FakePlayer(), library: FakeLibrary(), state: state, env: Dependencies(now: { 0 }, random: { _ in 0 }), settings: saved)
    let ref = try #require(store.state.current)
    let gen = store.state.playGen
    store.send(.position(5, generation: gen))  // the first action with the song: written at its place
    #expect(ResumeSpot(from: saved) == ResumeSpot(service: store.state.service, list: ref.playlist, track: ref.track, t: 5))
    store.send(.position(12, generation: gen))  // 7 s on: no write
    #expect(ResumeSpot(from: saved)?.t == 5)
    store.send(.position(20.4, generation: gen))  // 15 s on: written
    #expect(ResumeSpot(from: saved)?.t == 20)
    store.send(.position(22, generation: gen))
    store.send(.appInactive)  // the app leaves the front: the place as it is
    #expect(ResumeSpot(from: saved)?.t == 22)
    store.send(.position(24, generation: gen))
    store.send(.willQuit(openSeconds: nil))
    #expect(ResumeSpot(from: saved)?.t == 24)
}

/// A spot from the last run stays while this run has no song yet.
@MainActor @Test func aSpotFromTheLastRunStaysWhileNoSongIsOnScreen() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSpotFromTheLastRunStaysWhileNoSongIsOnScreen") }

    let saved = FakeSettings()
    ResumeSpot.save(ResumeSpot(service: .spotify, list: "L", track: "a", t: 61), to: saved)
    let store = Store(player: FakePlayer(), library: FakeLibrary(), state: mainMenu(), env: Dependencies(now: { 0 }, random: { _ in 0 }), settings: saved)
    store.send(.wheel(1)); store.send(.appInactive); store.send(.willQuit(openSeconds: nil))
    #expect(ResumeSpot(from: saved) == ResumeSpot(service: .spotify, list: "L", track: "a", t: 61))
}
