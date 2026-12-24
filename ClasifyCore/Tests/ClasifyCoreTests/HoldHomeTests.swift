import Testing
@testable import ClasifyCore

/// CLA-278 (Jason 01:34 JST 12-14, a pilot): MENU held on the wheel goes to the main menu.
@Suite struct HoldHomeTests {
    func screens(_ s: AppState) -> [Screen] { s.stack.map(\.screen) }

    @Test func aHeldMenuOnNowPlayingGoesToTheMainMenuAndTheSongPlaysOn() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aHeldMenuOnNowPlayingGoesToTheMainMenuAndTheSongPlaysOn") }

        var s = playing(2)
        #expect(screens(s).count > 2 && s.top.screen == .now && s.holdsHome)
        let song = s.current
        s.nowMode = .scrub  // a short MENU would only end the scrub
        let fx = send(&s, .holdHome)
        #expect(screens(s) == [.main] && s.nowMode == .volume)
        #expect(s.current == song && s.isPlaying && !fx.contains(.stop))  // the song goes on
        #expect(!s.holdsHome)  // on the main menu: a second hold does nothing
        let still = s
        #expect(send(&s, .holdHome) == [] && screens(s) == screens(still))
    }

    @Test func aHeldMenuIsTheSameAsShortMenusUntilTheMainMenu() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aHeldMenuIsTheSameAsShortMenusUntilTheMainMenu") }

        var held = playing(1), short = playing(1)
        send(&held, .holdHome)
        for _ in 0..<8 where short.top.screen != .main { send(&short, .menu) }
        #expect(screens(held) == screens(short) && held.top.sel == short.top.sel)
        #expect(held.hintsDone == short.hintsDone && held.navMove == short.navMove)
    }

    /// The Settings service switch acts as on a short MENU back from Settings.
    @Test func aHeldMenuFromSettingsWithAnotherServiceSwitchesIt() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aHeldMenuFromSettingsWithAnotherServiceSwitchesIt") }

        var s = playing()
        for _ in 0..<8 where s.top.screen != .main { send(&s, .menu) }
        s.top.sel = s.rows(for: s.top).firstIndex(of: .settings) ?? -1
        send(&s, .select, .select)  // Settings, then the Service row to Apple Music
        #expect(s.pendingService == .appleMusic)
        let fx = send(&s, .holdHome)
        #expect(fx.contains(.setService(.appleMusic)) && s.service == .appleMusic && s.pendingService == nil)
        #expect(s.top.screen == .login)  // the switch's login, as with a short MENU
    }

    /// Where it cannot go to the main menu, a held MENU is one MENU, as a slow press was before
    /// (its lift sent MENU). On the main menu that is nothing, as before.
    @Test func whereItCannotGoToTheMainMenuItIsOneMenu() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) whereItCannotGoToTheMainMenuItIsOneMenu") }

        func sameAsMenu(_ start: AppState, _ note: String) {
            var held = start, short = start
            let heldFx = send(&held, .holdHome), shortFx = send(&short, .menu)
            #expect(heldFx == shortFx && held.stack == short.stack && held.payStep == short.payStep, "\(note)")
        }
        // Setup is not done: back to Hello, as MENU.
        var s = activatedMac()
        s.stack = [Frame(screen: .hello), Frame(screen: .color)]
        #expect(!s.holdsHome)
        sameAsMenu(s, "setup")
        // The main menu is not at the bottom: a login screen.
        s = afterSetup()
        #expect(screens(s) == [.login] && !s.holdsHome)
        sameAsMenu(s, "login")
        // Flow steps on top of the main menu.
        for stay in AppState.holdStays {
            var t = mainMenu()
            t.stack.append(Frame(screen: stay))
            #expect(!t.holdsHome, "\(stay)")
            sameAsMenu(t, "\(stay)")
        }
        // On the main menu: nothing, as MENU there.
        s = mainMenu()
        let before = s.stack
        #expect(send(&s, .holdHome) == [] && s.stack == before)
    }

    @Test func aHeldMenuClosesANoticeAndAConfirmToo() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aHeldMenuClosesANoticeAndAConfirmToo") }

        var s = mainMenu()
        s.stack += [Frame(screen: .settings), Frame(screen: .confirm)]
        send(&s, .holdHome)
        #expect(screens(s) == [.main])
        s.stack += [Frame(screen: .about), Frame(screen: .betaNew)]
        send(&s, .holdHome)
        #expect(screens(s) == [.main])
    }
}
