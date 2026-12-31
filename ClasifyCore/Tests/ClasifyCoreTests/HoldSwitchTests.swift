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

    /// Focus track 2 plays on Now Playing, hold on.
    func held() -> AppState {
        var s = playing(2)
        s.platform = .phone
        send(&s, .setHold(true))
        return s
    }

    @Test(arguments: [
        Action.wheel(1), .select, .menu, .play, .next, .prev, .holdHome, .holdCenter, .toggleShuffle, .cycleRepeat,
        .nowCoverTap, .flowDrag(travel: 1), .flowLift(velocity: 0), .flowTap(index: 0), .wheelFollow(turned: 30), .wheelFollowEnd,
        .albumClose, .pageDrag(progress: 0.5), .songTap(row: 1), .barPlay, .barSongTap, .lockedTouch,
    ])
    func holdRefusesEveryTouchAndCountsIt(_ action: Action) {
        var s = held()
        var expected = s
        expected.lockedTouches = 1
        #expect(send(&s, action, now: 101).isEmpty)
        #expect(s == expected)  // nothing else moved
    }

    /// Volume buttons, headphones and the lock card work as today, and the music plays on.
    @Test func theLockCardAndTheMusicGoOnUnderHold() {
        var s = held()
        #expect(s.isPlaying)
        #expect(!send(&s, .transport(.playPause), now: 101).isEmpty)
        #expect(!s.isPlaying && s.lockedTouches == 0)
        s.service = .appleMusic
        send(&s, .volumeReported(30), now: 102)
        #expect(s.volume == 30 && s.lockedTouches == 0)
    }

    @Test func aLockedTouchCountsOnlyWithHoldOn() {
        var s = phone()
        send(&s, .lockedTouch)
        #expect(s.lockedTouches == 0 && !Action.lockedTouch.isUserInput)
        send(&s, .setHold(true), .lockedTouch, .setHold(false))
        #expect(s.lockedTouches == 1)
        send(&s, .select, now: 101)
        #expect(s.lockedTouches == 1 && s.stack.count == 2)  // hold off: a press works again
    }

    /// A finger that still drags the strip, or the thumb that turns it, when hold goes on: its lift
    /// is refused, so the strip must come to rest at once, on a cover.
    @Test func aStripThatStillMovesComesToRestWhenHoldGoesOn() {
        var s = withCoverFlow(tenAlbums)
        s.platform = .phone
        send(&s, .select, now: 150)
        var drag = s
        send(&drag, .flowDrag(travel: 0), .flowDrag(travel: 2.3), now: 160)
        send(&drag, .setHold(true), now: 160.1)
        #expect(drag.hold && drag.flowGesture == nil && drag.lockedTouches == 0)
        var turn = s
        send(&turn, .wheelFollow(turned: 40), now: 160)
        #expect(turn.wheelFollow != nil)
        send(&turn, .setHold(true), now: 160.1)
        #expect(turn.hold && turn.wheelFollow?.liftedAt == 160.1)
        send(&turn, .tick, now: 170)
        #expect(turn.wheelFollow == nil)
    }

    /// The switch stays where the person put it when the session ends (another Apple account).
    @Test func aResetKeepsTheSwitch() {
        var s = held()
        send(&s, .reset, now: 101)
        #expect(s.hold)
    }

    @Test func theRowIsTheThirdOfWheelAndTheStayOnRowIsGone() {
        var s = phone()
        s.stack += [Frame(screen: .settings), Frame(screen: .settingsGroup(.wheel))]
        #expect(s.rows(for: s.top) == [.clicker, .haptics, .holdSwitch])
        #expect(s.rows(for: Frame(screen: .settingsGroup(.screen))) == [.darkMode, .brightness])
        s.top.sel = 2
        send(&s, .select)
        #expect(!s.holdSwitchShown && s.top.screen == .settingsGroup(.wheel))
        send(&s, .select)
        #expect(s.holdSwitchShown)
        #expect(!mainMenu().rows(for: Frame(screen: .settings)).contains(.holdSwitch))
    }

    /// The old Stay On value does nothing and stays as it is.
    @Test func theOldStayOnValueIsNotReadOrWritten() {
        let store = FakeSettings()
        store.values["settings.keepScreenOn"] = "true"
        var s = phone()
        s.settings = Settings(from: store)
        #expect(!s.hold && !s.keepAwake(at: 0))
        s.settings.save(to: store)
        #expect(store.values["settings.keepScreenOn"] == "true")
    }

    /// Stay On's numbers: awake while a song plays, and 120 s after a stop.
    @Test func thePhoneStaysAwakeUntilTheMusicIsStoppedForTwoMinutes() {
        var s = held()
        #expect(s.playStoppedAt == nil && s.keepAwake(at: 10_000))
        s.isPlaying = false
        send(&s, .tick, now: 200)
        #expect(s.playStoppedAt == 200 && s.keepAwake(at: 319.9) && !s.keepAwake(at: 320))
        send(&s, .tick, now: 250)
        #expect(s.playStoppedAt == 200)  // the clock does not restart while stopped
        s.isPlaying = true
        send(&s, .tick, now: 400)
        #expect(s.playStoppedAt == nil && s.keepAwake(at: 400))
        send(&s, .wake, now: 400)  // it went dark meanwhile
        send(&s, .setHold(false), now: 401)
        #expect(!s.keepAwake(at: 401) && !s.darkDue(at: 1_000))
        s.isPlaying = false
        send(&s, .tick, now: 500)
        #expect(s.playStoppedAt == nil)  // off: no stop clock
        send(&s, .setHold(true), now: 600)  // on while stopped
        #expect(s.playStoppedAt == 600 && s.keepAwake(at: 719.9) && !s.keepAwake(at: 720))
        #expect(AppState.keepAwakeAfterStop == 120)
    }

    /// A refused touch still starts the 20 s to dark again, as any touch (the phone's `.touchDown`).
    @Test func aLockedTouchKeepsTheScreenLit() {
        var s = held()
        #expect(!s.darkDue(at: 119.9) && s.darkDue(at: 120))
        send(&s, .touchDown, .lockedTouch, now: 115)
        #expect(!s.darkDue(at: 134.9) && s.darkDue(at: 135))
    }

    /// A move of the switch is a touch, On and Off: the 10 s to Now Playing and the 20 s to dark
    /// start again (Codex on #1590).
    @Test func aMoveOfTheSwitchStartsBothClocksAgain() {
        var s = held()
        send(&s, .menu, now: 100)  // refused: the clocks stay
        s.stack = [Frame(screen: .main)]
        for (on, at) in [(false, 108.0), (true, 116.0)] {
            send(&s, .setHold(on), now: at)
            #expect(s.lastInputAt == at && s.lastTouchAt == at)
            #expect(!s.idleNowDue(at: at + 9.9) && s.idleNowDue(at: at + 10))
        }
        #expect(!s.darkDue(at: 135.9) && s.darkDue(at: 136))
    }

    /// The first touch on the dark screen only lights it, also on the switch: the phone lights at
    /// the finger's down, and the switch sends at its lift, which `WakeGate` drops.
    @Test func theWakingTouchOnTheSwitchDoesNotChangeHold() {
        var s = held()
        send(&s, .tick, now: 120)
        #expect(s.backlightDark)
        var early = s
        send(&early, .setHold(false), now: 121)  // with no touch seen first
        #expect(early.hold && !early.backlightDark)
        var gate = WakeGate()
        let lights = gate.touchBegan(dark: s.backlightDark)
        #expect(lights)
        send(&s, .wake, now: 121)
        gate.lifted(at: 121.1)
        #expect(gate.verdict(userInput: Action.setHold(false).isUserInput, dark: s.backlightDark, at: 121.12) == .drop)
        #expect(s.hold && !s.backlightDark)
        _ = gate.touchBegan(dark: s.backlightDark)  // the next touch works
        #expect(gate.verdict(userInput: true, dark: s.backlightDark, at: 121.5) == .pass)
    }

    @Test func aTouchCountsOnceHoweverManyInputsItSends() {
        var gate = HoldGate()
        gate.touchBegan()
        #expect(gate.verdict(.wheel(1), hold: false) == .pass)
        #expect(gate.locked() == .count)  // the finger came down on the wheel
        #expect(gate.verdict(.wheel(1), hold: true) == .drop && gate.verdict(.wheel(1), hold: true) == .drop)
        #expect(gate.verdict(.select, hold: true) == .drop)  // also after the lift
        #expect(gate.verdict(.setHold(false), hold: true) == .pass)  // the switch always works
        #expect(gate.verdict(.touchDown, hold: true) == .pass)
        gate.touchBegan()
        #expect(gate.verdict(.transport(.next), hold: true) == .count)  // the album screen's bar
        #expect(gate.verdict(.barPlay, hold: true) == .drop)
    }

    /// One call per real change, so the phone makes one click and one tap; none for the same end,
    /// a refused touch, the touch that lights the dark screen, or the Mac.
    @MainActor @Test func theStoreTellsEachChangeOfHoldOnce() {
        func store(_ state: AppState, _ platform: Platform) -> (Store, () -> Int) {
            let env = Dependencies(now: { 100 }, random: { _ in 0 })
            let store = Store(player: FakePlayer(), library: FakeLibrary(), state: state, env: env, settings: FakeSettings(), platform: platform)
            final class Count { var n = 0 }
            let count = Count()
            store.onHoldChange = { count.n += 1 }
            return (store, { count.n })
        }
        let (phone, changes) = store(phone(), .phone)
        phone.send(.setHold(true))
        #expect(changes() == 1)
        phone.send(.setHold(true))
        phone.send(.select)
        phone.send(.lockedTouch)
        #expect(changes() == 1)
        phone.send(.setHold(false))
        #expect(changes() == 2)
        var dark = held()
        dark.backlightDark = true
        let (sleeping, wakes) = store(dark, .phone)
        sleeping.send(.setHold(false))
        #expect(wakes() == 0 && sleeping.state.hold)
        let (mac, none) = store(mainMenu(), .mac)
        mac.send(.setHold(true))
        #expect(none() == 0 && !mac.state.hold)
    }
}
