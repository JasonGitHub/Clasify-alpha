import Testing
@testable import ClasifyCore

/// CLA-320 (Jason "ok" 12-15): "Added to Library" shows when the writer starts Apple's add, not
/// after it; only a later failure says "Can’t add this song". Every other built toast stays.
extension HoldCenterTests {
    /// The hold fired and its add runs.
    func holding() -> (state: AppState, id: String) {
        var s = phoneAdding()
        let id = s.current?.track ?? ""
        send(&s, .holdCenter)
        return (s, id)
    }

    @Test func theStartOfTheAddShowsAddedAtOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStartOfTheAddShowsAddedAtOnce") }

        let h = holding(); var s = h.state; let id = h.id
        #expect(s.toast.isEmpty)
        #expect(send(&s, .libraryAddStarted(track: id)) == [])
        #expect(s.toast == "Added to Library")
    }

    @Test func anEndThatAgreesShowsNoSecondToast() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anEndThatAgreesShowsNoSecondToast") }

        for result in [LibraryAdd.added, .alreadyIn] {  // .alreadyIn here: Apple's "already added" at the add
            let h = holding(); var s = h.state; let id = h.id
            send(&s, .libraryAddStarted(track: id))
            s.toast = ""
            send(&s, .libraryAddEnded(result, track: id))
            #expect(s.toast.isEmpty)
        }
    }

    @Test func aFailureAfterTheStartSaysItCannotAdd() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailureAfterTheStartSaysItCannotAdd") }

        for result in [LibraryAdd.failed, .offline] {
            let h = holding(); var s = h.state; let id = h.id
            send(&s, .libraryAddStarted(track: id))
            send(&s, .libraryAddEnded(result, track: id))
            #expect(s.toast == "Can’t add this song")
        }
    }

    /// No start: the checks ended it (already in, offline, no catalog song): its own toast, as before.
    @Test func anEndWithNoStartShowsItsOwnToast() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anEndWithNoStartShowsItsOwnToast") }

        for (result, toast) in [(LibraryAdd.alreadyIn, "Already in Library"), (.offline, "You’re offline right now"), (.failed, "Can’t add this song")] {
            let h = holding(); var s = h.state; let id = h.id
            send(&s, .libraryAddEnded(result, track: id))
            #expect(s.toast == toast)
        }
    }

    /// (d) The song changed: a start shows nothing; a late failure after "Added" is dropped.
    @Test func afterTheSongChangedTheStartAndALateFailureShowNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) afterTheSongChangedTheStartAndALateFailureShowNothing") }

        let h = holding(); var s = h.state; let id = h.id
        s.current?.track = id + "-next"
        send(&s, .libraryAddStarted(track: id))
        #expect(s.toast.isEmpty)
        let h2 = holding(); var shown = h2.state; let first = h2.id
        send(&shown, .libraryAddStarted(track: first))
        shown.current?.track = first + "-next"
        shown.toast = ""
        send(&shown, .libraryAddEnded(.failed, track: first))
        #expect(shown.toast.isEmpty)
    }

    /// (c) A second hold of the same song while its add runs starts no second add.
    @Test func aSecondHoldDuringTheAddStartsNoSecondAdd() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSecondHoldDuringTheAddStartsNoSecondAdd") }

        let h = holding(); var s = h.state; let id = h.id
        #expect(send(&s, .holdCenter) == [] && s.toast.isEmpty)  // the first toast comes
        send(&s, .libraryAddStarted(track: id))
        s.toast = ""
        #expect(send(&s, .holdCenter) == [] && s.toast == "Added to Library")  // says it again
        send(&s, .libraryAddEnded(.added, track: id))
        #expect(send(&s, .holdCenter) == [.addToLibrary(track: id)])  // ended: a new hold asks again
    }

    /// CTO on #908: an add whose answer the Store drops (`serviceGen`) or that a session end
    /// forgets leaves no entry, so a later hold of that song adds again. Service switch:
    /// `.libraryWords`; reset: a new state; every session end: `signOut()`.
    @Test func noAddStaysRunningAfterTheSessionOrServiceChanges() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noAddStaysRunningAfterTheSessionOrServiceChanges") }

        let ends: [Action] = [.libraryWords(.appleMusic), .reset, .expire, .accountChanged]
        for end in ends {
            var s = holding().state
            #expect(!s.addsRunning.isEmpty)
            send(&s, end)
            #expect(s.addsRunning.isEmpty, "after \(end)")
        }
    }

    @Test func theStartIsNotThePersonsInput() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStartIsNotThePersonsInput") }

        #expect(!Action.libraryAddStarted(track: "a").isUserInput)
    }

    /// The store passes the writer's start on, so the toast shows before the add ends.
    @MainActor @Test func theStoreSaysAddedWhenTheWriterStarts() async {
        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: phoneAdding(),
                          env: Dependencies(now: { 0 }, random: { _ in 0 }), platform: .phone)
        let writer = StartWriter()
        writer.store = store
        store.libraryWriter = writer
        store.send(.holdCenter)
        await waitFor(store) { _ in writer.ended }
        #expect(writer.toastAtStart == "Added to Library")
    }
}

/// CLA-320: a writer that notes the store's toast right after it said it starts the add.
@MainActor final class StartWriter: LibraryWriter {
    weak var store: Store?
    var toastAtStart = ""
    var ended = false
    func add(_ track: String, willAdd: @escaping @MainActor () -> Void) async -> LibraryAdd {
        willAdd()
        toastAtStart = store?.state.toast ?? ""
        ended = true
        return .added
    }
}
