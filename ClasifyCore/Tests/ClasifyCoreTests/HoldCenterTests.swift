import Testing
@testable import ClasifyCore

/// #809: the center held on Now Playing adds the playing song to the library, on the iPhone.
@Suite struct HoldCenterTests {
    /// The iPhone, on Now Playing, playing an Apple Music song, with a library writer.
    func phoneAdding() -> AppState {
        var s = playing(2)
        s.platform = .phone
        s.service = .appleMusic
        s.hasLibraryWriter = true
        s.toast = ""
        return s
    }

    @Test func onlyTheIPhoneWithAWriterHoldsTheCenter() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyTheIPhoneWithAWriterHoldsTheCenter") }

        #expect(Features(.phone).libraryAdd && !Features(.mac).libraryAdd && !Features(.macStore).libraryAdd)
        let s = phoneAdding()
        #expect(s.top.screen == .now && s.centerHoldAdds)
        var noWriter = s
        noWriter.hasLibraryWriter = false  // the app gave no writer
        var mac = s
        mac.platform = .mac
        var store = s
        store.platform = .macStore
        var spotify = s
        spotify.service = .spotify
        var noSong = s
        noSong.current = nil
        var menu = s
        send(&menu, .menu)  // off Now Playing
        for other in [noWriter, mac, store, spotify, noSong, menu] { #expect(!other.centerHoldAdds) }
    }

    @Test func theHoldAsksTheWriterToAddThePlayingSong() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theHoldAsksTheWriterToAddThePlayingSong") }

        var s = phoneAdding()
        let id = s.current?.track ?? ""
        let before = (s.stack, s.nowMode, s.isPlaying)
        #expect(send(&s, .holdCenter) == [.addToLibrary(track: id)])
        #expect(s.stack == before.0 && s.nowMode == before.1 && s.isPlaying == before.2 && s.toast.isEmpty)
    }

    @Test func offlineTheHoldSaysSoAndAddsNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) offlineTheHoldSaysSoAndAddsNothing") }

        var s = phoneAdding()
        s.offline = true
        #expect(send(&s, .holdCenter) == [])
        #expect(s.toast == "You’re offline right now")
    }

    /// A hold that comes where it cannot add (a race: the song or the screen changed) does
    /// nothing: no Select, no toast, no effect.
    @Test func aHoldCenterThatCannotAddDoesNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aHoldCenterThatCannotAddDoesNothing") }

        var noWriter = phoneAdding()
        noWriter.hasLibraryWriter = false
        var noSong = phoneAdding()
        noSong.current = nil
        for start in [playing(2), mainMenu(), noWriter, noSong] {
            var s = start
            let before = (s.stack, s.nowMode, s.toast, s.isPlaying)
            #expect(send(&s, .holdCenter) == [])
            #expect(s.stack == before.0 && s.nowMode == before.1 && s.toast == before.2 && s.isPlaying == before.3)
        }
    }

    @Test func eachEndShowsItsToast() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) eachEndShowsItsToast") }

        let words: [(LibraryAdd, String)] = [
            (.added, "Added to Library"), (.alreadyIn, "Already in Library"),
            (.offline, "You’re offline right now"), (.failed, "Can’t add this song"),
        ]
        for (result, toast) in words {
            var s = phoneAdding()
            let id = s.current?.track ?? ""
            #expect(send(&s, .libraryAddEnded(result, track: id)) == [])
            #expect(result.toast == toast && s.toast == toast)
        }
    }

    @Test func aLateEndForAnEarlierSongShowsNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLateEndForAnEarlierSongShowsNothing") }

        var s = phoneAdding()
        let id = s.current?.track ?? ""
        send(&s, .libraryAddEnded(.added, track: id + "-before"))
        #expect(s.toast.isEmpty)
    }

    @Test func aResetKeepsTheWriter() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aResetKeepsTheWriter") }

        var s = phoneAdding()
        send(&s, .reset)
        #expect(s.hasLibraryWriter && s.platform == .phone)
    }

    @Test func theHoldIsThePersonsInputAndTheEndIsNot() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theHoldIsThePersonsInputAndTheEndIsNot") }

        #expect(Action.holdCenter.isUserInput)
        #expect(!Action.libraryAddEnded(.added, track: "a").isUserInput)
    }

    /// The store runs the add with its writer, and answers with how it ended.
    @MainActor @Test func theStoreAddsWithItsWriter() async {
        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: phoneAdding(),
                          env: Dependencies(now: { 0 }, random: { _ in 0 }), platform: .phone)
        #expect(!store.state.hasLibraryWriter)  // a new store has none until the app gives one
        let writer = FakeWriter(answer: .alreadyIn)
        store.libraryWriter = writer
        #expect(store.state.hasLibraryWriter && store.state.centerHoldAdds)
        let id = store.state.current?.track ?? ""
        store.send(.holdCenter)
        await waitFor(store) { !$0.toast.isEmpty }
        #expect(writer.added == [id] && store.state.toast == "Already in Library")
        store.libraryWriter = nil
        #expect(!store.state.hasLibraryWriter && !store.state.centerHoldAdds)
    }
}

@MainActor final class FakeWriter: LibraryWriter {
    let answer: LibraryAdd
    var added: [String] = []
    init(answer: LibraryAdd) { self.answer = answer }
    /// CLA-320: the writer starts Apple's add (after its checks) for these answers only.
    func add(_ track: String, willAdd: @escaping @MainActor () -> Void) async -> LibraryAdd {
        added.append(track)
        if answer != .alreadyIn { willAdd() }
        return answer
    }
}
