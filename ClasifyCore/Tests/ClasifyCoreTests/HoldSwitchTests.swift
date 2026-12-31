import Testing
@testable import ClasifyCore

/// CLA-455 (Jason "Build it" 15:03 JST 12-31): the hold switch on the iPhone's body.
@Suite struct HoldSwitchTests {
    func phone() -> AppState {
        var s = mainMenu()
        s.platform = .phone
        return s
    }

    @Test func theSwitchTurnsHoldOnAndOffOnThePhoneOnly() {
        var s = phone()
        #expect(!s.hold && s.lockedTouches == 0)  // off after an app start
        send(&s, .setHold(true))
        #expect(s.hold)
        send(&s, .setHold(false))
        #expect(!s.hold)
        #expect(Features(.phone).holdSwitch && !Features(.mac).holdSwitch && !Features(.macStore).holdSwitch)
        var mac = mainMenu()
        send(&mac, .setHold(true))
        #expect(!mac.hold)
    }

    @Test func holdIsNeverSavedAndHideIs() {
        var s = phone()
        #expect(s.holdSwitchShown)  // Show by default
        s.hold = true
        s.holdSwitchShown = false
        let store = FakeSettings()
        s.settings.save(to: store)
        #expect(store.values["settings.holdSwitch"] == "false")
        var next = phone()
        next.settings = Settings(from: store)
        #expect(!next.holdSwitchShown && !next.hold)
        next.holdSwitchShown = true
        next.settings.save(to: store)
        #expect(store.values["settings.holdSwitch"] == nil && Settings(from: store).holdSwitchShown)
    }
}
