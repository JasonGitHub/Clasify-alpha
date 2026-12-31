import Testing
@testable import ClasifyCore

/// CLA-462 (Jason's "go" 01:42 JST 1-1): one light tap when the iPhone app turns on its side and one when it turns back.
@Suite struct SideTurnTapTests {
    /// The app in front and allowed to turn since second 10.
    func settled() -> SideTurnTap {
        var tap = SideTurnTap()
        tap.front(true, at: 10)
        tap.allowed(true, at: 10)
        return tap
    }

    func phone(_ shape: PhoneScreen = .tall) -> AppState {
        var s = InnerAlbumsTests.apple()
        s.platform = .phone
        s.phoneScreen = shape
        return s
    }

    /// Sends the window's new shape, as the phone shell does. True when that turn taps.
    func turn(_ s: inout AppState, to shape: PhoneScreen, _ tap: SideTurnTap, _ display: DisplayKind = .phone, at now: Double = 20) -> Bool {
        let old = s.phoneScreen
        send(&s, .screenShape(shape), now: now)
        return tap.taps(from: old, in: s, display: display, at: now)
    }

    /// iOS says that the app is turned to `way` now. True when that is a flip that taps.
    func flips(_ tap: inout SideTurnTap, to way: InnerTurn, _ s: AppState, _ display: DisplayKind = .phone, at now: Double) -> Bool {
        tap.flips(to: way, in: s, display: display, at: now)
    }

    @Test func eachTurnTapsOnce() {
        var s = phone()
        #expect(turn(&s, to: .wide, settled()) && s.innerShows)
        #expect(!turn(&s, to: .wide, settled()))  // the same shape again, or the other side
        #expect(turn(&s, to: .tall, settled()) && !s.innerShows)
        #expect(!turn(&s, to: .tall, settled()))
    }

    @Test func aHeldPhoneGivesNoTapAndHoldOffWhileSidewaysGivesOne() {
        var s = phone()
        send(&s, .setHold(true), now: 19)
        #expect(!turn(&s, to: .tall, settled()))  // the app stays upright
        var forced = s  // also if iOS turns the window anyway (a resizable window)
        #expect(!turn(&forced, to: .wide, settled()))
        send(&s, .setHold(false), now: 30)
        #expect(turn(&s, to: .wide, settled(), at: 30.02))  // at once: hold off starts no wait
    }

    @Test func aStartWithThePhoneOnItsSideGivesNoTap() {
        var s = phone()
        #expect(!turn(&s, to: .wide, SideTurnTap()))
        var tap = SideTurnTap()
        tap.front(true, at: 10)
        s = phone()
        #expect(!turn(&s, to: .wide, tap, at: 13))  // not allowed yet: no login so far
        tap.allowed(true, at: 13)
        s = phone()
        #expect(!turn(&s, to: .wide, tap, at: 13.9))
        #expect(turn(&s, to: .tall, tap, at: 14))  // the person's first turn after it
    }

    @Test func comingBackToTheFrontAlreadyTurnedGivesNoTap() {
        for (from, to) in [(PhoneScreen.tall, PhoneScreen.wide), (.wide, .tall)] {
            var tap = settled(), s = phone(from)
            tap.front(false, at: 15)
            #expect(!turn(&s, to: to, tap) && !tap.lands)  // iOS turns the window while away
            tap.front(true, at: 20)
            s = phone(from)
            #expect(!turn(&s, to: to, tap, at: 20.5))
            s = phone(from)
            #expect(turn(&s, to: to, tap, at: 21) && tap.lands)
        }
    }

    /// The same news twice does not start the wait again.
    @Test func onlyAChangeStartsTheWait() {
        var tap = settled(), s = phone()
        tap.front(true, at: 20)
        tap.allowed(true, at: 20)
        #expect(turn(&s, to: .wide, tap, at: 20))
    }

    @Test func theDuoNeverTaps() {
        for display in [DisplayKind.duoInner, .duoOuter, .iPad, .unknown] {
            for (from, to) in [(PhoneScreen.short, PhoneScreen.wide), (.wide, .short), (.tall, .wide), (.wide, .tall), (.short, .tall)] {
                var s = phone(from)
                #expect(!turn(&s, to: to, settled(), display), "\(display) \(from) \(to)")
            }
        }
        var s = phone(.short)
        #expect(!turn(&s, to: .tall, settled()))
    }

    /// CLA-463 (Jason, build 220: "if you flip 180 of the sideways, theres no tap"): from one side to
    /// the other the window stays wide, and the turn taps once.
    @Test func aFlipFromSideToSideTapsOnce() {
        var tap = settled()
        let s = phone(.wide)
        #expect(!flips(&tap, to: .right, s, at: 20))  // turned from upright: `taps` has it
        #expect(flips(&tap, to: .left, s, at: 21))
        #expect(!flips(&tap, to: .left, s, at: 21.1))  // the same news again
        #expect(flips(&tap, to: .right, s, at: 22))
        #expect(!flips(&tap, to: .none, s, at: 23))  // upright
        #expect(!flips(&tap, to: .left, s, at: 24))
    }

    @Test func aFlipFollowsTheRulesOfATurn() {
        func flip(_ s: AppState, _ display: DisplayKind = .phone, at now: Double = 20, _ change: (inout SideTurnTap) -> Void = { _ in }) -> Bool {
            var tap = settled()
            _ = flips(&tap, to: .right, s, display, at: 12)
            change(&tap)
            return flips(&tap, to: .left, s, display, at: now)
        }
        let wide = phone(.wide)
        #expect(flip(wide))
        var held = wide
        held.hold = true
        #expect(!flip(held))
        for display in [DisplayKind.duoInner, .duoOuter, .iPad, .unknown] { #expect(!flip(wide, display), "\(display)") }
        #expect(!flip(phone(.tall)))  // the album screen does not show
        #expect(!flip(wide) { $0.front(false, at: 15) })  // away
        #expect(!flip(wide, at: 20.5) { $0.front(false, at: 15); $0.front(true, at: 20) })  // just back
        // Flipped while away: that side is known, so the next flip taps.
        var tap = settled()
        _ = flips(&tap, to: .right, wide, at: 12)
        tap.front(false, at: 15)
        #expect(!flips(&tap, to: .left, wide, at: 16))
        tap.front(true, at: 20)
        #expect(!flips(&tap, to: .left, wide, at: 22))
        #expect(flips(&tap, to: .right, wide, at: 23))
    }

    /// The tap is the icons' light one, at the Haptics level; Off has none.
    @Test func theLevelSetsTheTap() {
        #expect(HapticFeel.feel(.icon, at: .off) == nil)
        #expect(HapticFeel.feel(.icon, at: .light) == .impact(.light, nil))
    }
}
