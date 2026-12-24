import Testing
@testable import ClasifyCore

/// Tech debt review (way A, step 1): the apps' 250 ms beat, as `Beat` gives it.
@Suite struct BeatTests {
    /// A state with no timer due and the day part not due, on the main menu.
    func calm(_ platform: Platform) -> AppState {
        var s = AppState(platform: platform)
        s.stack = [Frame(screen: .main)]
        s.daySendAt = 1_000_000
        return s
    }

    func sends(_ steps: [BeatStep]) -> [Action] {
        steps.compactMap { if case .send(let a) = $0 { a } else { nil } }
    }

    @Test func aCalmMacBeatOnlyPrefetchesCovers() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aCalmMacBeatOnlyPrefetchesCovers") }

        var beat = Beat()
        let s = calm(.mac)
        #expect(!s.tickDue(at: 100))
        #expect(beat.mac(s, now: 100) == [.prefetchCovers])
    }

    /// Today's order on the Mac, all steps at once.
    @Test func theMacOrderIsWarmPrefetchLookTickDayRaise() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacOrderIsWarmPrefetchLookTickDayRaise") }

        var beat = Beat()
        var s = calm(.mac)
        s.signedIn = true; s.service = .spotify
        s.stack = [Frame(screen: .spotifyApp)]
        s.toastUntil = 50  // a timer ran out
        s.daySendAt = 0  // the first part of the day
        s.beatUntil = 200
        #expect(beat.mac(s, now: 100)
            == [.spotifyWarm(true), .prefetchCovers, .lookForSpotifyApp, .send(.tick), .send(.daySend), .raiseWindow])
    }

    /// The pre-warm goes out once on each edge, and never for Apple Music or the store app.
    @Test func thePrewarmFollowsTheSpotifySignInEdges() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePrewarmFollowsTheSpotifySignInEdges") }

        var beat = Beat()
        var s = calm(.mac)
        s.signedIn = true; s.service = .spotify
        #expect(beat.mac(s, now: 1).first == .spotifyWarm(true))
        #expect(!beat.mac(s, now: 2).contains(.spotifyWarm(true)))  // once
        s.service = .appleMusic
        #expect(beat.mac(s, now: 3).first == .spotifyWarm(false))
        #expect(!beat.mac(s, now: 4).contains(.spotifyWarm(false)))
        var store = Beat(), apple = calm(.macStore)
        apple.signedIn = true; apple.service = .spotify  // cannot happen; still no pre-warm
        #expect(!store.mac(apple, now: 1).contains { if case .spotifyWarm = $0 { true } else { false } })
    }

    /// While the Spotify App screen shows, the Mac looks for the app every 3 s, not on every beat.
    @Test func theSpotifyAppLookIsEveryThreeSeconds() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSpotifyAppLookIsEveryThreeSeconds") }

        var beat = Beat()
        var s = calm(.mac)
        s.stack = [Frame(screen: .spotifyApp)]
        var looks: [Double] = []
        for i in 0..<28 {
            let now = 100 + Double(i) * 0.25
            if beat.mac(s, now: now).contains(.lookForSpotifyApp) { looks.append(now) }
        }
        #expect(looks == [100, 103, 106])
        s.stack = [Frame(screen: .main)]
        #expect(!beat.mac(s, now: 200).contains(.lookForSpotifyApp))
    }

    /// The window comes to the front once per beat edge; never on "You’re all set" or while the
    /// browser leads.
    @Test func theWindowRaisesOncePerEdge() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theWindowRaisesOncePerEdge") }

        var beat = Beat()
        var s = calm(.mac)
        s.beatUntil = 500
        #expect(beat.mac(s, now: 1).contains(.raiseWindow))
        #expect(!beat.mac(s, now: 2).contains(.raiseWindow))
        s.beatUntil = 0
        _ = beat.mac(s, now: 3)
        s.beatUntil = 500
        #expect(beat.mac(s, now: 4).contains(.raiseWindow))  // a new edge
        var other = Beat()
        s.stack = [Frame(screen: .yourMusic)]
        #expect(!other.mac(s, now: 5).contains(.raiseWindow))
        s.stack = [Frame(screen: .main)]
        s.activateHandOver = true  // CLA-153: the browser leads
        #expect(s.browserLeads && !other.mac(s, now: 6).contains(.raiseWindow))
    }

    @Test func theMacSendsTheDayPartOnlyWhenDue() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacSendsTheDayPartOnlyWhenDue") }

        var beat = Beat()
        var s = calm(.mac)
        #expect(!sends(beat.mac(s, now: 100)).contains(.daySend))
        s.daySendAt = 90
        #expect(sends(beat.mac(s, now: 100)) == [.daySend])
    }

    /// The phone: today's order, no day part (no analytics), no Mac steps.
    @Test func thePhoneOrderIsPrefetchCoversLockTouchTickBadge() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePhoneOrderIsPrefetchCoversLockTouchTickBadge") }

        let beat = Beat()
        var s = calm(.phone)
        s.daySendAt = 0  // due, but the phone never sends it
        s.keepScreenOn = true
        s.toastUntil = 50
        #expect(beat.phone(s, now: 100, fingerDown: true)
            == [.prefetchCovers, .rememberCovers, .updateLockCard, .send(.touchDown), .send(.tick), .badgeLog])
        #expect(beat.phone(calm(.phone), now: 100, fingerDown: false) == [.prefetchCovers, .rememberCovers, .updateLockCard, .badgeLog])
    }

    /// CLA-226: a held finger counts as a touch only with Keep Screen On, and not while dark (the
    /// touch that lights the screen does that).
    @Test func aHeldFingerIsATouchOnlyWhileLitWithKeepScreenOn() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aHeldFingerIsATouchOnlyWhileLitWithKeepScreenOn") }

        let beat = Beat()
        var s = calm(.phone)
        #expect(!sends(beat.phone(s, now: 1, fingerDown: true)).contains(.touchDown))  // Keep Screen On off
        s.keepScreenOn = true
        #expect(sends(beat.phone(s, now: 1, fingerDown: true)).contains(.touchDown))
        #expect(!sends(beat.phone(s, now: 1, fingerDown: false)).contains(.touchDown))
        s.backlightDark = true
        #expect(!sends(beat.phone(s, now: 1, fingerDown: true)).contains(.touchDown))
    }

    /// After the sends: brightness, idle timer, then the battery line, from the new state.
    @Test func afterTheSendsThePhoneFollowsDarkAndKeepAwake() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) afterTheSendsThePhoneFollowsDarkAndKeepAwake") }

        let beat = Beat()
        var s = calm(.phone)
        s.backlightDark = true
        #expect(beat.phoneAfterSends(s, now: 100) == [.backlight(dark: true), .keepAwake(s.keepAwake(at: 100)), .batteryLog])
        s.backlightDark = false
        #expect(beat.phoneAfterSends(s, now: 100).first == .backlight(dark: false))
    }

    /// CLA-318: the quality mark line reads the copy from the top of the beat, so it is in the
    /// first list, after the sends; it is never in the after list.
    @Test func theBadgeLineUsesTheStateBeforeTheSends() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theBadgeLineUsesTheStateBeforeTheSends") }

        let beat = Beat()
        var s = calm(.phone)
        #expect(beat.phone(s, now: 100, fingerDown: false).last == .badgeLog)
        s.backlightDark = true
        #expect(!beat.phoneAfterSends(s, now: 100).contains(.badgeLog))
        #expect(beat.phoneAfterSends(s, now: 100).last == .batteryLog)
    }

    @Test func theBeatIsAQuarterSecond() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theBeatIsAQuarterSecond") }

        #expect(Beat.every == .milliseconds(250) && Beat.spotifyLookEvery == 3)
    }
}
