import Testing
@testable import ClasifyCore

/// CLA-268 (Jason 22:19-22:20 JST 12-13): Settings shows "My Songs", "Albums Only" and "Library
/// Only". The saved raw values stay as they were, so a choice saved before loads the same.
@Suite struct SettingsWordsTests {
    @Test func theShownWordsAreCapitalizedAndTheOthersStay() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theShownWordsAreCapitalizedAndTheOthersStay") }

        #expect(ArtistShows.mySongs.shown == "My Songs" && ArtistShows.popular.shown == "Popular")
        #expect(CoverFlowShows.albumsOnly.shown == "Albums Only" && CoverFlowShows.all.shown == "All")
        #expect(SongsScope.libraryOnly.shown == "Library Only" && SongsScope.all.shown == "All")
    }

    @Test func aChoiceSavedBeforeLoadsAndSavesTheSame() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aChoiceSavedBeforeLoadsAndSavesTheSame") }

        let store = FakeSettings()
        store.values = ["settings.artists": "My songs", "settings.coverFlow": "Albums only", "settings.songs": "Library only"]
        let loaded = Settings(from: store)
        #expect(loaded.artistShows == .mySongs && loaded.coverFlowShows == .albumsOnly && loaded.songsScope == .libraryOnly)
        loaded.save(to: store)
        #expect(store.values["settings.artists"] == "My songs" && store.values["settings.coverFlow"] == "Albums only")
        #expect(store.values["settings.songs"] == "Library only")
    }
}
