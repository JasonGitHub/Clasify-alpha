import Testing
@testable import ClasifyCore

/// CLA-226 (Jason 21:31 JST 12-14): the iPhone's "Keep Screen On" row, after Screen and before
/// Clicker, Off by default. On keeps the phone from locking by itself until the music has been
/// stopped for 2 minutes. The Mac has no row and never keeps the screen on.
@Suite struct KeepScreenOnTests {
    func phone() -> AppState {
        var s = mainMenu()
        s.platform = .phone
        return s
    }

    @Test func onlyThePhoneHasTheRowAfterScreenAndBeforeClicker() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyThePhoneHasTheRowAfterScreenAndBeforeClicker") }

        #expect(Features(.phone).keepScreenOn && !Features(.mac).keepScreenOn && !Features(.macStore).keepScreenOn)
        let rows = phone().rows(for: Frame(screen: .settingsGroup(.screen)))  // CLA-373: the Screen group's last row
        let at = rows.firstIndex(of: .keepScreenOn)
        #expect(at.map { rows[$0 - 1] } == .brightness && at == rows.count - 1)  // CLA-360: Brightness after Screen
        #expect(!mainMenu().rows(for: Frame(screen: .settings)).contains(.keepScreenOn))
    }

    @Test func aPressOnTheRowTurnsItOnAndOff() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPressOnTheRowTurnsItOnAndOff") }

        var s = phone()
        #expect(!s.keepScreenOn)  // Off by default
        s.stack.append(Frame(screen: .settings))
        s.stack.append(Frame(screen: .settingsGroup(.screen)))  // CLA-373
        s.top.sel = s.rows(for: s.top).firstIndex(of: .keepScreenOn) ?? -1
        send(&s, .select)
        #expect(s.keepScreenOn && s.top.screen == .settingsGroup(.screen) && s.settings.keepScreenOn)
        send(&s, .select)
        #expect(!s.keepScreenOn && !s.settings.keepScreenOn)
    }

    @Test func onIsSavedAndOffWritesNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onIsSavedAndOffWritesNothing") }

        let store = FakeSettings()
        var saved = Settings()
        saved.keepScreenOn = true
        saved.save(to: store)
        #expect(store.values["settings.keepScreenOn"] == "true")
        var s = phone()
        s.settings = Settings(from: store)
        #expect(s.keepScreenOn)
        saved.keepScreenOn = false
        saved.save(to: store)
        #expect(store.values["settings.keepScreenOn"] == nil)
        #expect(!Settings(from: store).keepScreenOn)
        // The Mac never takes it, even with a saved "true".
        store.values["settings.keepScreenOn"] = "true"
        var mac = mainMenu()
        mac.settings = Settings(from: store)
        #expect(!mac.keepScreenOn && !mac.keepAwake(at: 0))
    }

    @Test func thePhoneStaysAwakeUntilTheMusicIsStoppedForTwoMinutes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePhoneStaysAwakeUntilTheMusicIsStoppedForTwoMinutes") }

        var s = phone()
        s.keepScreenOn = true
        s.isPlaying = true
        send(&s, .tick, now: 100)
        #expect(s.playStoppedAt == nil && s.keepAwake(at: 10_000))  // a song plays: always awake
        s.isPlaying = false
        send(&s, .tick, now: 200)
        #expect(s.playStoppedAt == 200)
        #expect(s.keepAwake(at: 319.9) && !s.keepAwake(at: 320))  // 2 minutes after the stop
        send(&s, .tick, now: 250)
        #expect(s.playStoppedAt == 200)  // the clock does not restart while stopped
        s.isPlaying = true
        send(&s, .tick, now: 400)
        #expect(s.playStoppedAt == nil && s.keepAwake(at: 400))  // playing again: awake again
        s.keepScreenOn = false
        #expect(!s.keepAwake(at: 400))  // Off: as today
        s.isPlaying = false
        send(&s, .tick, now: 500)
        #expect(s.playStoppedAt == nil)  // Off: no stop clock, the state is as before
        s.keepScreenOn = true
        send(&s, .tick, now: 600)
        #expect(s.playStoppedAt == 600 && s.keepAwake(at: 719.9) && !s.keepAwake(at: 720))  // turned On while stopped
        #expect(AppState.keepAwakeAfterStop == 120)
    }
}
