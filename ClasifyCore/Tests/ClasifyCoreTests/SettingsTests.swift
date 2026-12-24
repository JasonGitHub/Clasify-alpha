import Testing
@testable import ClasifyCore

/// UserDefaults in memory: string values by key.
final class FakeSettings: SettingsStore {
    var values: [String: String] = [:]
    var writes = 0
    func string(forKey key: String) -> String? { values[key] }
    func set(_ value: Any?, forKey key: String) { values[key] = value as? String; writes += 1 }
}

@Test func settingsLoadTheDefaultsWhenNothingIsSaved() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) settingsLoadTheDefaultsWhenNothingIsSaved") }

    #expect(Settings().menuBar)  // card AN.1, 346: the menu bar icon is On by default
    var fresh = Settings()
    fresh.arrived = false  // a new Mac has not seen the arrival (change 288)
    fresh.bodyOn = true  // CLA-196 (Jason 01:25 JST 12-04): Body is on when `body.on` is not set
    #expect(Settings(from: FakeSettings()) == fresh)
    #expect(Settings() == AppState().settings)
}

/// Jason 15:33 JST 11-22: Black is the default color. A Mac that set up before, with no saved
/// color, set up on Silver and stays Silver.
@Test func blackIsTheDefaultColorAndAnOldSetUpMacStaysSilver() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) blackIsTheDefaultColorAndAnOldSetUpMacStaysSilver") }

    #expect(AppState().deviceColor == .black && Settings().deviceColor == .black)
    #expect(Settings(from: FakeSettings()).deviceColor == .black)  // a fresh Mac
    let old = FakeSettings()
    old.values = ["setup.done": "true"]
    #expect(Settings(from: old).deviceColor == .silver)
    old.values["settings.deviceColor"] = "Black"
    #expect(Settings(from: old).deviceColor == .black)  // a saved color stays
    old.values = ["setup.done": "false"]
    #expect(Settings(from: old).deviceColor == .black)  // setup not done: the new default
}

@Test func settingsLoadTheSavedValuesAndSkipUnknownOnes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) settingsLoadTheSavedValuesAndSkipUnknownOnes") }

    let store = FakeSettings()
    var saved = Settings()
    saved.shuffle = true; saved.repeatMode = .one; saved.deviceColor = .black; saved.clicker = false; saved.lockScreen = false
    saved.menuBar = false
    saved.service = .appleMusic
    saved.songsScope = .libraryOnly  // CLA-223: not the default
    saved.setupDone = true
    saved.hintsDone = [.menu]
    saved.tourOn = true; saved.tourHides = [.tourPlay: 2, .tourNext: 1]
    saved.bodyOn = true  // the default with no `body.on` key
    saved.coverFlowShows = .albumsOnly  // CLA-220
    saved.artistShows = .popular  // CLA-259
    saved.save(to: store)
    #expect(store.values == [
        "settings.shuffle": "true", "settings.repeat": "One",
        "settings.deviceColor": "Black", "settings.clicker": "false", "settings.lockScreen": "false",  // CLA-219: no settings.albumArt
        "settings.menuBar": "false", "settings.service": "Apple Music", "setup.done": "true", "hints.done": "menu",
        "hints.tour": "true", "hints.hides": "tour.next:1,tour.play:2", "arrive.done": "true",
        "activate.done": "false", "settings.body": "Classic", "settings.nanoColor": "Black",
        "settings.songs": "Library only",
        "settings.coverFlow": "Albums only",
        "settings.artists": "Popular",
    ])
    #expect(Settings(from: store) == saved)
    store.values = [
        "settings.shuffle": "yes", "settings.repeat": "Twice", "settings.albumArt": "On", "settings.deviceColor": "Gold",
        "settings.clicker": "1", "settings.lockScreen": "off", "settings.menuBar": "no", "settings.service": "Tidal", "setup.done": "yes", "hints.done": "later",
        "settings.songs": "Everything",
        "hints.tour": "yes", "hints.hides": "later:2,tour.play:x", "arrive.done": "yes",
        "settings.coverFlow": "Some",
        "settings.artists": "Hits",
        "settings.nowPlayingBar": "true",  // #1186: the old key is read no more
    ]
    var defaults = Settings()
    defaults.arrived = false
    defaults.bodyOn = true
    #expect(Settings(from: store) == defaults)  // unknown values give the defaults
}

@MainActor @Test func storeLoadsSettingsAtLaunchAndSavesThemWhenTheyChange() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) storeLoadsSettingsAtLaunchAndSavesThemWhenTheyChange") }

    let saved = FakeSettings()
    // CLA-219: a saved Album Art value is ignored: covers show, and the value stays as it was.
    saved.values = ["settings.albumArt": "Off", "settings.clicker": "false", "settings.repeat": "One", "arrive.done": "true"]
    let player = FakePlayer()
    let store = Store(player: player, library: FakeLibrary(), state: mainMenu(), env: Dependencies(now: { 0 }, random: { _ in 0 }), settings: saved)
    #expect(store.state.isHalf(.main) && !store.state.clicker && !store.state.shuffle && store.state.repeatMode == .one)
    #expect(player.calls == ["shuffle false", "repeat One"])  // the player knows them before it plays
    store.send(.wheel(1))  // no setting changes: nothing is written
    #expect(saved.writes == 0)
    store.send(.toggleShuffle)
    #expect(saved.values["settings.shuffle"] == "true" && saved.values["settings.albumArt"] == "Off")
    store.send(.cycleRepeat)
    #expect(saved.values["settings.repeat"] == "Off")  // One, then Off
    store.send(.reset)  // the saved settings stay
    #expect(store.state.shuffle && store.state.isHalf(.main) && saved.values["settings.albumArt"] == "Off")
    #expect(Settings(from: saved) == store.state.settings)
}

/// Change 288: the arrival shows once ever. Its own key, so a new setup does not show it again.
@MainActor @Test func storeSavesTheArrivalAndKeepsItThroughAReset() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) storeSavesTheArrivalAndKeepsItThroughAReset") }

    let saved = FakeSettings()
    saved.values = ["setup.done": "true"]  // an install from before change 288
    let store = Store(player: FakePlayer(), library: FakeLibrary(), state: mainMenu(), env: Dependencies(now: { 0 }, random: { _ in 0 }), settings: saved)
    #expect(!store.state.arrived)  // it sees the arrival once
    store.send(.arrived)
    #expect(saved.values["arrive.done"] == "true")
    saved.values["setup.done"] = nil
    #expect(Settings(from: saved).arrived)  // deleting setup.done alone does not show it again
    store.send(.reset)
    #expect(store.state.arrived && saved.values["arrive.done"] == "true")
}
