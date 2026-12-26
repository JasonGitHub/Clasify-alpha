import Testing

@testable import ClasifyCore

/// #1264 point 5 (Jason chose "Yes, MENU goes back" 15:35 JST 12-26): on the iPhone's retry after
/// "Can’t reach Apple Music", the main menu waits in its loading look. MENU there shows
/// "Can’t reach" again, as MENU goes back in the other lists. No time limit; Center and the
/// wheel stay as built. A read that answers after MENU keeps its lists and changes no screen.
@Suite struct PhoneRetryMenuTests {
    let base = PhoneRetryReadTests()

    func send(_ s: inout AppState, _ action: Action, at now: Double) { base.send(&s, action, at: now) }
    func look(_ s: AppState) -> String { base.look(s) }
    func songs(_ s: AppState) -> Int? { s.library.first { $0.id == s.albumsList }?.tracks.count }

    /// "Can’t reach", Center (the retry) at 120, no answer up to 130. Gives the state and the
    /// retry's read token.
    func waiting() -> (AppState, Int) {
        var s = base.cantReach(listsFailed: true)
        send(&s, .select, at: 120)
        let token = s.top.token
        for t in stride(from: 120.5, through: 130, by: 0.5) { send(&s, .tick, at: t) }
        return (s, token)
    }

    /// Today MENU does nothing there (the menu is the only screen): this is the red test.
    @Test func menuDuringARetryShowsCantReachAgain() {
        var (s, _) = waiting()
        #expect(look(s) == "main loading")
        send(&s, .menu, at: 130.2)
        #expect(look(s) == "yourMusic error" && s.stack.count == 1 && !s.setupDone, "\(look(s))")
        #expect(s.firstRun.retryRead == nil)
    }

    /// The read works after MENU: the lists are kept, and no screen comes over "Can’t reach"
    /// (the person left the wait; a screen they did not ask for would come by itself). Setup is
    /// not done, so the next Center is the retry again, never the Mac's setup screen.
    @Test func aReadThatWorksAfterMenuKeepsItsListsAndNoScreenComes() {
        var (s, token) = waiting()
        send(&s, .menu, at: 130.2)
        send(&s, .tracksLoaded(token: token, playlist: s.albumsList, tracks: base.songs), at: 131)
        for t in stride(from: 131.25, through: 135, by: 0.25) { send(&s, .tick, at: t) }
        #expect(look(s) == "yourMusic error" && s.stack.count == 1 && !s.setupDone, "\(look(s))")
        #expect(songs(s) == 30, "the late read's songs were lost")
        send(&s, .select, at: 136)
        #expect(look(s) == "main loading" && s.firstRun.retried, "\(look(s))")
    }

    /// The read fails after MENU: nothing changes.
    @Test func aReadThatFailsAfterMenuChangesNothing() {
        var (s, token) = waiting()
        send(&s, .menu, at: 130.2)
        let before = s.stack
        send(&s, .tracksLoaded(token: token, playlist: s.albumsList, tracks: nil), at: 131)
        #expect(s.stack == before && look(s) == "yourMusic error" && !s.setupDone)
    }

    /// A second Try Again after MENU: a new read; the first read's late answer keeps its songs
    /// but does not end the new wait; the new read's answer opens the main menu.
    @Test func aSecondTryAgainAfterMenuWaitsForItsOwnRead() {
        var (s, first) = waiting()
        send(&s, .menu, at: 130.2)
        send(&s, .select, at: 131)
        let second = s.top.token
        #expect(look(s) == "main loading" && second != first)
        send(&s, .tracksLoaded(token: first, playlist: s.albumsList, tracks: base.songs), at: 132)
        #expect(look(s) == "main loading" && !s.setupDone && songs(s) == 30, "\(look(s))")
        send(&s, .tracksLoaded(token: second, playlist: s.albumsList, tracks: base.songs), at: 133)
        #expect(look(s) == "main" && s.setupDone, "\(look(s))")
        // MENU a second time on the second wait goes back too.
        var again = waiting().0
        send(&again, .menu, at: 130.2)
        send(&again, .select, at: 131)
        send(&again, .menu, at: 131.5)
        #expect(look(again) == "yourMusic error")
    }

    /// Center and the wheel on the waiting menu stay as built: they do nothing.
    @Test func centerAndTheWheelStayAsBuilt() {
        var (s, token) = waiting()
        let before = s.stack
        send(&s, .wheel(3), at: 130.2)
        send(&s, .select, at: 130.4)
        send(&s, .wheel(-2), at: 130.6)
        #expect(s.stack == before && s.top.token == token)
    }

    /// The Mac keeps the built retry: there MENU on the loading first read does nothing, as before.
    @Test func theMacRetryIgnoresMenuAsBuilt() {
        var s = AppState(platform: .mac)
        s.service = .appleMusic
        send(&s, .libraryWords(.appleMusic), at: 100)
        var frame = Frame(screen: .yourMusic, token: 1)
        frame.error = true
        s.stack = [frame]
        send(&s, .select, at: 120)
        let before = s.stack
        send(&s, .menu, at: 121)
        #expect(s.stack == before && look(s) == "yourMusic loading")
    }
}
