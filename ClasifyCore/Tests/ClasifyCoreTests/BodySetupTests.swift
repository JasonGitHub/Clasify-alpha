import Testing
@testable import ClasifyCore

/// CLA-196 (Jason 12-03): with the test flag `body.on`, setup has "Pick Your myPod" after Hello,
/// then the body's colors; the events say the body. With the flag off, nothing changes.
@Suite struct BodySetupTests {
    func events(_ s: inout AppState, _ actions: Action..., now: Double) -> [BetaEvent] {
        let e = Dependencies(now: { now }, random: { _ in 0 })
        return reduceDeep(&s, actions, e).compactMap { (fx: Effect) -> BetaEvent? in
            if case .track(let event) = fx { return event }
            return nil
        }
    }

    /// The first launch at 100, on Hello, with the flag as given.
    func onHello(flag: Bool) -> AppState {
        var s = AppState()
        s.bodyOn = flag
        _ = events(&s, .spotifyAppFound(true), .launch, .restored(token: 1, ok: false), now: 100)
        return s
    }

    @Test func offHelloOpensTheColorStepAsBefore() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) offHelloOpensTheColorStepAsBefore") }

        var s = onHello(flag: false)
        s.body = .nano  // a nano chosen before the flag went off
        #expect(events(&s, .select, now: 110) == [.setupStep(.color, seconds: 10, service: .spotify)])
        #expect(s.top.screen == .color && s.rows(for: s.top) == [.color(.black), .color(.silver)])
        let sent = events(&s, .select, now: 115)
        #expect(sent == [.setupStep(.pickMusic, seconds: 15, service: .spotify, color: .black)])
        #expect(sent.first?.properties["body"] == nil)
    }

    @Test func onThePickShowsTheTurnedBodyAndThenItsColors() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onThePickShowsTheTurnedBodyAndThenItsColors") }

        var s = onHello(flag: true)
        s.deviceColor = .silver; s.nanoColor = .pink  // a Pink left from the old rule counts for nothing
        #expect(events(&s, .select, now: 110).isEmpty)  // Pick Your myPod is no step of its own
        #expect(s.top.screen == .pickBody && s.rows(for: s.top) == [.pickBody(.classic), .pickBody(.nano)])
        #expect(s.top.sel == 0 && s.shownBody == .classic && s.shownColor == .silver && s.colorAt == 110)
        _ = events(&s, .wheel(1), now: 111)
        #expect(s.shownBody == .nano && s.shownColor == .silver && s.body == .classic && s.colorTurnAt == 111)  // a turn tries it on
        let sent = events(&s, .select, now: 112)
        #expect(sent == [.setupStep(.color, seconds: 12, service: .spotify, body: .nano)])
        #expect(sent.first?.properties["body"] == .text("nano"))
        #expect(s.body == .nano && s.top.screen == .color && s.rows(for: s.top) == DeviceColor.allCases.map { .color($0) })
        #expect(s.top.sel == 1 && s.shownColor == .silver && s.colorAt == 112 && s.colorTurnAt == 0)
        _ = events(&s, .wheel(1), now: 113)
        _ = events(&s, .wheel(1), now: 113.5)
        let picked = events(&s, .select, now: 114)
        #expect(picked == [.setupStep(.pickMusic, seconds: 14, service: .spotify, color: .blue)])
        #expect(picked.first?.properties["color"] == .text("blue") && s.nanoColor == .blue && s.deviceColor == .black)
    }

    @Test func menuGoesBackOneStepAndTheColorStepKeepsTheBody() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) menuGoesBackOneStepAndTheColorStepKeepsTheBody") }

        var s = onHello(flag: true)
        _ = events(&s, .select, .wheel(1), .select, now: 110)
        #expect(s.top.screen == .color && s.body == .nano)
        _ = events(&s, .menu, now: 111)
        #expect(s.top.screen == .pickBody && s.top.sel == 1 && s.shownBody == .nano)
        _ = events(&s, .menu, now: 112)
        #expect(s.top.screen == .hello && s.helloAt == 112 && s.shownBody == .nano)
    }

    /// Codex on #553: a body picked again after MENU back is sent again with the new body.
    @Test func aBodyPickedAgainAfterMenuIsSentAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aBodyPickedAgainAfterMenuIsSentAgain") }

        var s = onHello(flag: true)
        #expect(events(&s, .select, .select, now: 110) == [.setupStep(.color, seconds: 10, service: .spotify, body: .classic)])
        _ = events(&s, .menu, now: 111)
        #expect(s.top.screen == .pickBody)
        _ = events(&s, .wheel(1), now: 112)
        #expect(events(&s, .select, now: 113) == [.setupStep(.color, seconds: 13, service: .spotify, body: .nano)])
    }

    @Test func dayActiveSaysTheBodyOnlyWithTheFlag() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) dayActiveSaysTheBodyOnlyWithTheFlag") }

        let day = DayUse(day: 20261203, weekday: 5)
        #expect(BetaEvent.dayActive(day, service: .spotify, color: .silver).properties["body"] == nil)
        let p = BetaEvent.dayActive(day, service: .spotify, color: .red, body: .nano).properties
        #expect(p["body"] == .text("nano") && p["color"] == .text("red"))
        var s = mainMenu()
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: "l0"); s.isPlaying = true
        s.bodyOn = true; s.body = .nano; s.nanoColor = .green
        _ = events(&s, .position(1, generation: s.playGen), .position(2, generation: s.playGen), now: 1_000)
        let sent = events(&s, .willQuit(openSeconds: nil), now: 1_010).filter { $0.name == "day_active" }
        #expect(sent.first.map { $0.properties["body"] == .text("nano") && $0.properties["color"] == .text("green") } == true)
    }

    @Test func aBodyOrNanoColorChangeCountsInTheSettingsFlagOnlyWithTheFlag() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aBodyOrNanoColorChangeCountsInTheSettingsFlagOnlyWithTheFlag") }

        var on = Settings()
        let before = on.choices
        on.body = .nano
        #expect(on.choices == before)  // flag off: as before
        on.bodyOn = true
        let nano = on.choices
        on.nanoColor = .red
        #expect(nano != on.choices)
        on.body = .classic
        #expect(nano.count == before.count + 2 && on.choices != nano)
    }
}
