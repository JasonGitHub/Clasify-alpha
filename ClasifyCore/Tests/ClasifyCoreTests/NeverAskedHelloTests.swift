import Testing
@testable import ClasifyCore

/// #1289 (Jason's build OK 16:27 JST 12-24, Designer 3's card "Yes, show Hello", mock chip
/// "12 · Never asked"): myPod is set up, but this iPhone was never asked for Apple Music access
/// (a new phone). The launch's restore never asks and fails. The phone shows the built first-run
/// Hello, not the login screen with Spotify's words: the center asks for access, Allow runs
/// "Music" to the main menu, as the first run does. The Mac and Spotify keep the login screen.
@Suite struct NeverAskedHelloTests {
    func on(_ body: () -> Void) { AppState.$firstRunFadeOn.withValue(true, operation: body) }

    /// A set-up phone with Apple Music, its saved color, hints and last song (CLA-331).
    static func setUpPhone() -> AppState {
        var s = AppState(platform: .phone)
        s.service = .appleMusic
        send(&s, .libraryWords(.appleMusic))
        s.setupDone = true
        s.hintsDone = [.menu, .playPause]
        s.current = TrackRef(playlist: Playlist.libraryID, track: "t0")
        return s
    }

    @Test func neverAskedShowsTheBuiltHello() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) neverAskedShowsTheBuiltHello") }

        on {
            var s = Self.setUpPhone()
            send(&s, .launch, now: 100)
            #expect(s.stack == [Frame(screen: .main)] && s.restoring, "the check runs behind the main menu, as before")
            send(&s, .restored(token: s.authAttempt, ok: false), now: 100.5)
            #expect(s.stack.map(\.screen) == [.hello], "Hello, not the login: \(s.stack.map(\.screen))")
            #expect(!s.setupDone, "the first run plays again")
            #expect(s.firstRunBox.value.openingAt == 100.5, "the hello opening plays")
            // Kept: the hints that were done and the last song (paused, CLA-331).
            #expect(s.hintsDone == [.menu, .playPause] && s.current == TrackRef(playlist: Playlist.libraryID, track: "t0"))
        }
    }

    @Test func theCenterAsksAndAllowRunsMusic() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCenterAsksAndAllowRunsMusic") }

        on {
            var s = Self.setUpPhone()
            send(&s, .launch, now: 100)
            send(&s, .restored(token: s.authAttempt, ok: false), now: 100.5)
            let fx = send(&s, .select, now: 101)  // Hello: the Apple Music login asks
            #expect(fx.contains(.logIn(token: s.top.token)), "the center asks for access")
            send(&s, .authDone(token: s.top.token, ok: true), now: 103)
            #expect(s.top.screen == .yourMusic && s.top.loading, "Allow: Music")
            #expect(s.firstRunBox.value.startAt == 103, "the first run's flow starts")
        }
    }

    @Test func dontAllowShowsAccessIsOff() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) dontAllowShowsAccessIsOff") }

        on {
            var s = Self.setUpPhone()
            send(&s, .launch, now: 100)
            send(&s, .restored(token: s.authAttempt, ok: false), now: 100.5)
            send(&s, .select, now: 101)
            send(&s, .accessDenied(token: s.top.token), now: 103)
            #expect(s.stack.map(\.screen) == [.accessOff])
        }
    }

    /// The same after iOS says the Apple Account changed to one this iPhone never asked about.
    @Test func anAccountChangeToANeverAskedAccountShowsHello() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAccountChangeToANeverAskedAccountShowsHello") }

        on {
            var s = Self.setUpPhone()
            s.signedIn = true; s.stack = [Frame(screen: .main)]
            send(&s, .accountChanged, now: 100)
            send(&s, .restored(token: s.authAttempt, ok: false), now: 100.5)
            #expect(s.stack.map(\.screen) == [.hello] && !s.setupDone)
        }
    }

    /// The open Duo keeps "Welcome to myPod" / "Close your iPhone to set up.", held wide.
    @Test func theOpenDuoKeepsTheWelcome() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theOpenDuoKeepsTheWelcome") }

        on {
            var s = Self.setUpPhone()
            send(&s, .screenShape(.wide), now: 99)
            send(&s, .launch, now: 100)
            send(&s, .restored(token: s.authAttempt, ok: false), now: 100.5)
            #expect(s.innerLook == .welcome)
            #expect(PhoneScreen.turning(sidewaysAllowed: s.sidewaysAllowed, holdsWide: s.innerHoldsWide,
                                        displayShortSide: 669) == .wideOnly)
        }
    }

    /// The Mac keeps the login screen, with Apple Music and with Spotify.
    @Test func theMacKeepsTheLoginScreen() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacKeepsTheLoginScreen") }

        for service in [MusicService.appleMusic, .spotify] {
            var s = AppState(platform: .mac)
            s.service = service; s.setupDone = true; s.spotifyApp = true; s.activated = true
            send(&s, .launch, now: 100)
            send(&s, .restored(token: s.authAttempt, ok: false), now: 100.5)
            #expect(s.stack.map(\.screen) == [.login] && s.setupDone, "\(service)")
        }
    }
}
