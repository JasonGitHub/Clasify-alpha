import Testing
@testable import ClasifyCore

/// #1267 (Jason's Simulator log 18:12 JST 12-24, after he turned the open Duo): the rule asks
/// wide only and the mask is landscape ("mask landscape (display 669 pt)"), but iOS gives a tall
/// 669 x 951 window ("shape tall sent") and the upright player shows. The approved behavior is
/// that the open Duo always shows the album screen. Way B: the tall inner window is sent as
/// `.wide` and the album screen is drawn turned (`InnerTurn`).
@Suite struct DuoTallInnerWindowTests {
    /// The inner display's short side and its tall window, from the log.
    static let side = 669.0, width = 669.0, height = 951.0

    @Test func theOpenDuoShowsTheAlbumsInATallInnerWindow() {
        let r = Self.tallInnerWindow()
        #expect(r.turns == .wideOnly, "the rule asks wide only, as the log says")
        #expect(r.look == .albums, "the open Duo shows the album screen (log: shape tall sent, upright player)")
    }

    @inline(never) static func tallInnerWindow() -> (turns: PhoneTurns, look: InnerLook) {
        var s = InnerAlbumsTests.wide()
        let turns = PhoneScreen.turning(sidewaysAllowed: s.sidewaysAllowed, holdsWide: s.innerHoldsWide, displayShortSide: side)
        send(&s, .screenShape(PhoneScreen.sent(PhoneScreen.shape(width: width, height: height), displayShortSide: side, turns: turns)))
        return (turns, s.innerLook)
    }

    @Test func onlyATallWindowOnTheInnerDisplayThatTurnsWideOnlyIsSentWide() {
        #expect(PhoneScreen.sent(.tall, displayShortSide: 669, turns: .wideOnly) == .wide)
        #expect(PhoneScreen.sent(.wide, displayShortSide: 669, turns: .wideOnly) == .wide)
        // The album screen may not show here: upright as before.
        #expect(PhoneScreen.sent(.tall, displayShortSide: 669, turns: .upright) == .tall)
        // Phones (on their side or not), the outer display and iPads are as before.
        #expect(PhoneScreen.sent(.tall, displayShortSide: 440, turns: .any) == .tall)
        #expect(PhoneScreen.sent(.wide, displayShortSide: 440, turns: .any) == .wide)
        #expect(PhoneScreen.sent(.short, displayShortSide: 466, turns: .upright) == .short)
        #expect(PhoneScreen.sent(.wide, displayShortSide: 466, turns: .upright) == .short)
        #expect(PhoneScreen.sent(.tall, displayShortSide: 744, turns: .any) == .tall)
        #expect(PhoneScreen.sent(.tall, displayShortSide: 669, turns: .wideOnly, innerScreenShown: false) == .tall)
    }

    @Test func theTurnFollowsTheLastWideWayOnlyInATallInnerWindow() {
        func turn(_ w: Double, _ h: Double, side: Double = 669, turns: PhoneTurns = .wideOnly, last: InnerTurn) -> InnerTurn {
            InnerTurn.of(width: w, height: h, displayShortSide: side, turns: turns, lastWide: last)
        }
        #expect(turn(669, 951, last: .left) == .left)
        #expect(turn(669, 951, last: .right) == .right)
        #expect(turn(669, 951, last: .none) == .right)  // never wide yet
        #expect(turn(951, 669, last: .left) == .none)  // held wide: drawn as it is
        #expect(turn(669, 951, turns: .upright, last: .left) == .none)
        #expect(turn(669, 951, turns: .any, last: .left) == .none)
        #expect(turn(440, 956, side: 440, turns: .any, last: .left) == .none)  // a phone
        #expect(turn(466, 678, side: 466, turns: .upright, last: .left) == .none)  // the outer display
        #expect(turn(744, 1133, side: 744, turns: .any, last: .left) == .none)  // an iPad mini
        #expect(InnerTurn.none.degrees == 0 && InnerTurn.left.degrees == -90 && InnerTurn.right.degrees == 90)
    }

    @Test func theTurnedScreenIsLaidOutAtTheWideSize() {
        for turn in [InnerTurn.left, .right] {
            let size = turn.contentSize(width: Self.width, height: Self.height)
            #expect(size.width == 951 && size.height == 669, "\(turn)")
        }
        let same = InnerTurn.none.contentSize(width: 951, height: 669)
        #expect(same.width == 951 && same.height == 669)
    }

    @Test func aTouchLandsWhereItIsOnTheTurnedScreen() {
        let w = Self.width, h = Self.height
        // Turned right: the screen's top is at the window's right edge.
        let right = InnerTurn.right
        #expect(right.contentPoint(x: w, y: 0, width: w, height: h) == (0, 0))  // its top left
        #expect(right.contentPoint(x: 0, y: h, width: w, height: h) == (h, w))  // its bottom right
        #expect(right.contentPoint(x: w, y: h, width: w, height: h) == (h, 0))  // its top right
        // Turned left: the screen's top is at the window's left edge.
        let left = InnerTurn.left
        #expect(left.contentPoint(x: 0, y: h, width: w, height: h) == (0, 0))
        #expect(left.contentPoint(x: w, y: 0, width: w, height: h) == (h, w))
        #expect(left.contentPoint(x: 0, y: 0, width: w, height: h) == (h, 0))
        // The window's middle is the screen's middle; not turned, a point stays.
        for turn in [InnerTurn.left, .right] {
            #expect(turn.contentPoint(x: w / 2, y: h / 2, width: w, height: h) == (h / 2, w / 2))
        }
        #expect(InnerTurn.none.contentPoint(x: 10, y: 20, width: 951, height: 669) == (10, 20))
    }

    @Test func aFingersMoveIsTheSameMoveOnTheTurnedScreen() {
        let w = Self.width, h = Self.height
        for turn in [InnerTurn.none, .left, .right] {
            let a = turn.contentPoint(x: 100, y: 300, width: w, height: h)
            let b = turn.contentPoint(x: 160, y: 220, width: w, height: h)
            let move = turn.contentVector(dx: 60, dy: -80)
            #expect(move.dx == b.x - a.x && move.dy == b.y - a.y, "\(turn)")
        }
        // A swipe along the strip (the screen's width): down the window when turned right.
        #expect(InnerTurn.right.contentVector(dx: 0, dy: 100) == (100, 0))
        #expect(InnerTurn.left.contentVector(dx: 0, dy: -100) == (100, 0))
    }

    @Test func theFoldStaysInTheScreensMiddleAndTheSidesTurnWithIt() {
        let w = Self.width, h = Self.height
        // The Duo's fold crosses the tall window at half its height; on the turned screen it is
        // again the line at half its width, as held wide.
        for turn in [InnerTurn.left, .right] {
            for x in [0.0, 200, w] {
                #expect(turn.contentPoint(x: x, y: h / 2, width: w, height: h).x == h / 2, "\(turn)")
            }
        }
        #expect(InnerTurn.right.contentInsets(top: 1, left: 2, bottom: 3, right: 4) == (4, 1, 2, 3))
        #expect(InnerTurn.left.contentInsets(top: 1, left: 2, bottom: 3, right: 4) == (2, 3, 4, 1))
        #expect(InnerTurn.none.contentInsets(top: 1, left: 2, bottom: 3, right: 4) == (1, 2, 3, 4))
    }

    @Test func theLogLineNamesTheTurnAndTheWindow() {
        #expect(InnerTurn.left.line(width: 669, height: 951) == "inner turned: left, window 669 x 951")
        #expect(InnerTurn.none.line(width: 951, height: 669.4) == "inner turned: none, window 951 x 669")
    }

    /// The shape the app sends for a window on a display, with the state's own turning rule.
    static func sent(_ s: AppState, width: Double, height: Double, side: Double) -> PhoneScreen {
        let turns = PhoneScreen.turning(sidewaysAllowed: s.sidewaysAllowed, holdsWide: s.innerHoldsWide, displayShortSide: side)
        return PhoneScreen.sent(PhoneScreen.shape(width: width, height: height), displayShortSide: side, turns: turns)
    }

    @Test func turningTheOpenDuoUprightKeepsAnOpenAlbumOpen() {
        var s = InnerAlbumsTests.wide()
        send(&s, .flowTap(index: 5), now: 100)
        send(&s, .flowTap(index: 5), now: 110)
        #expect(s.inner.open)
        send(&s, .screenShape(Self.sent(s, width: 669, height: 951, side: 669)), now: 111)
        #expect(s.phoneScreen == .wide && s.inner.open && s.innerLook == .albums)
    }

    @Test func aFoldAndUnfoldWhileTurnedFollowThePlan() {
        // F4: an album open at the fold is in the middle again, closed, after an unfold that
        // comes as a tall inner window.
        var s = InnerAlbumsTests.wide()
        send(&s, .flowTap(index: 5), now: 100)
        send(&s, .flowTap(index: 5), now: 110)
        send(&s, .screenShape(Self.sent(s, width: 669, height: 951, side: 669)), now: 111)  // turned
        send(&s, .screenShape(Self.sent(s, width: 466, height: 678, side: 466)), now: 112)  // folded
        #expect(s.phoneScreen == .short && !s.inner.open && s.inner.keepMiddle)
        send(&s, .screenShape(Self.sent(s, width: 669, height: 951, side: 669)), now: 113)  // unfolded, tall
        #expect(s.phoneScreen == .wide && !s.inner.open && !s.inner.keepMiddle && s.inner.middle == s.coverFlowAlbums[5].id)
    }

    @Test func aFoldMidSwipeWhileTurnedStopsTheStripAndTheUnfoldStartsAsF1() {
        var s = InnerAlbumsTests.wide()
        send(&s, .screenShape(Self.sent(s, width: 669, height: 951, side: 669)), now: 99)  // turned
        send(&s, .flowDrag(travel: -3.4), now: 100)
        send(&s, .screenShape(Self.sent(s, width: 466, height: 678, side: 466)), now: 100)  // F5
        #expect(s.inner.drag == nil && s.inner.glide == nil && s.inner.middle == s.coverFlowAlbums[3].id)
        send(&s, .screenShape(Self.sent(s, width: 669, height: 951, side: 669)), now: 101)
        #expect(s.innerShows && s.inner.middle == nil && s.innerIndex == 0)  // F1: nothing played
    }

    @Test func anIPhoneTurnedUprightStillLeavesTheAlbumScreen() {
        // F7 on a phone: as before, a tall window there is today's screen.
        var s = InnerAlbumsTests.wide()
        #expect(Self.sent(s, width: 440, height: 956, side: 440) == .tall)
        send(&s, .screenShape(Self.sent(s, width: 440, height: 956, side: 440)), now: 100)
        #expect(!s.innerShows && s.top.screen == .main)
    }

    @Test func theInnerDisplaysOwnLooksStayInATallWindowToo() {
        // #1265: before setup is done the inner display holds its welcome look wide only.
        var s = InnerAlbumsTests.apple()
        s.setupDone = false
        send(&s, .screenShape(Self.sent(s, width: 669, height: 951, side: 669)))
        #expect(s.innerLook == .welcome)
    }
}

/// #1267 way B (Jason's Simulator run 18:27 JST 12-24): once turned, the turn never followed the
/// window again. The tracker follows every turn of the device, with one log line each.
@Suite struct InnerTurnTrackerTests {
    @Test func theTurnFollowsWideTallWideTallWithOneLineEach() {
        var t = InnerTurnTracker()
        var lines: [String] = []
        func see(_ w: Double, _ h: Double, _ way: InnerTurn = .none) {
            if let line = t.update(width: w, height: h, displayShortSide: 669, turns: .wideOnly, wideWay: way) { lines.append(line) }
        }
        see(951, 669, .left)
        #expect(t.turn == .none && t.lastWide == .left)
        see(669, 951)
        #expect(t.turn == .left)
        see(951, 669, .left)
        #expect(t.turn == .none)
        see(669, 951)
        #expect(t.turn == .left)
        #expect(lines == ["inner turned: left, window 669 x 951, tall portrait", "inner turned: none, window 951 x 669",
                          "inner turned: left, window 669 x 951, tall portrait"])
    }

    @Test func theSameSizeAgainChangesNothing() {
        var t = InnerTurnTracker()
        #expect(t.update(width: 669, height: 951, displayShortSide: 669, turns: .wideOnly, wideWay: .none) != nil)
        for _ in 0..<50 {
            #expect(t.update(width: 669, height: 951, displayShortSide: 669, turns: .wideOnly, wideWay: .none) == nil)
        }
        #expect(t.turn == .right)
    }

    @Test func aFirstUnfoldHeldTallSaysNoWideWayWasSeen() {
        var t = InnerTurnTracker()
        #expect(t.update(width: 669, height: 951, displayShortSide: 669, turns: .wideOnly, wideWay: .none)
                == "inner turned: right, window 669 x 951, tall portrait, no wide way seen yet")
    }

    @Test func theLastWideWayDecidesTheDirection() {
        var t = InnerTurnTracker()
        _ = t.update(width: 951, height: 669, displayShortSide: 669, turns: .wideOnly, wideWay: .right)
        _ = t.update(width: 669, height: 951, displayShortSide: 669, turns: .wideOnly, wideWay: .none)
        #expect(t.turn == .right)
        _ = t.update(width: 951, height: 669, displayShortSide: 669, turns: .wideOnly, wideWay: .left)
        _ = t.update(width: 669, height: 951, displayShortSide: 669, turns: .wideOnly, wideWay: .none)
        #expect(t.turn == .left)
    }

    @Test func aTurnFromOneWideWayToTheOtherIsKeptAtTheSameSize() {
        // Codex on #1329: landscapeLeft straight to landscapeRight keeps 951 x 669.
        var t = InnerTurnTracker()
        _ = t.update(width: 951, height: 669, displayShortSide: 669, turns: .wideOnly, wideWay: .left)
        #expect(t.update(width: 951, height: 669, displayShortSide: 669, turns: .wideOnly, wideWay: .right) == nil)
        #expect(t.lastWide == .right)
        _ = t.update(width: 669, height: 951, displayShortSide: 669, turns: .wideOnly, wideWay: .none)
        #expect(t.turn == .right)
    }

    @Test func aNewRuleOnTheSameWindowIsSeenAgain() {
        var t = InnerTurnTracker()
        _ = t.update(width: 669, height: 951, displayShortSide: 669, turns: .wideOnly, wideWay: .none)
        #expect(t.update(width: 669, height: 951, displayShortSide: 669, turns: .upright, wideWay: .none) == "inner turned: none, window 669 x 951")
        #expect(t.turn == .none)
    }

    @Test func aFoldToTheOuterDisplayEndsTheTurn() {
        var t = InnerTurnTracker()
        _ = t.update(width: 669, height: 951, displayShortSide: 669, turns: .wideOnly, wideWay: .none)
        _ = t.update(width: 466, height: 678, displayShortSide: 466, turns: .upright, wideWay: .none)
        #expect(t.turn == .none)
    }
}

/// #1267 way B (Builder 5's Duo run 51587941163, iOS 27.3): once turned, the layout read went
/// 669 x 951, 951 x 951, 669 x 951, ... every 5-20 ms (4,784 lines). The scene's window stays
/// 669 x 951, and the turn follows the scene.
@Suite struct WindowSizeTests {
    @Test func layoutReadsWhileTurnedDoNotEndTheTurn() {
        var t = InnerTurnTracker()
        var lines: [String] = []
        func see(scene: (Double, Double), layout: (Double, Double), way: InnerTurn = .none) {
            let size = WindowSize.pick(scene: (width: scene.0, height: scene.1), layout: (width: layout.0, height: layout.1))
            if let line = t.update(width: size.width, height: size.height, displayShortSide: 669, turns: .wideOnly, wideWay: way) {
                lines.append(line)
            }
        }
        see(scene: (951, 669), layout: (951, 669), way: .left)
        for i in 0..<200 {
            see(scene: (669, 951), layout: i.isMultiple(of: 2) ? (669, 951) : (951, 951))
        }
        #expect(lines == ["inner turned: left, window 669 x 951, tall portrait"])
        #expect(t.turn == .left)
    }

    @Test func theFirstLayoutBeforeTheWindowHasAScene() {
        let size = WindowSize.pick(scene: nil, layout: (440, 956))
        #expect(size.width == 440 && size.height == 956)
        let empty = WindowSize.pick(scene: (0, 0), layout: (440, 956))
        #expect(empty.width == 440 && empty.height == 956)
    }

    @Test func theClosedDuoUsesItsOuterWindow() {
        let size = WindowSize.pick(scene: (466, 678), layout: (669, 951))
        #expect(size.width == 466 && size.height == 678)
        #expect(PhoneScreen.sent(PhoneScreen.shape(width: size.width, height: size.height), displayShortSide: 466, turns: .upright) == .short)
    }

    @Test func anIPadWindowInSplitViewUsesItsOwnSize() {
        // Split View or Stage Manager: the scene's window, not the screen (744 x 1133 iPad mini).
        let size = WindowSize.pick(scene: (320, 1133), layout: (744, 1133))
        #expect(size.width == 320 && size.height == 1133)
    }
}

/// #1267 (Builder 5's Duo run 51601365513, run4 pictures; Jason's Simulator log): the turn comes
/// from the last wide way AND the tall window's own way. Ground truth: run4 "turn-left-tall"
/// (last wide landscapeLeft, tall portrait, "inner turned: left") shows the picture exactly as
/// "back-wide-1" (iOS's own wide window), so (landscapeLeft, portrait) is `.left`. The tall window
/// upside down is 180 degrees from portrait, so the turn there is the other one ("turn-right-tall"
/// showed `.left` 180 degrees off).
@Suite struct InnerTurnTallWayTests {
    func turn(last: InnerTurn, upsideDown: Bool) -> InnerTurn {
        InnerTurn.of(width: 669, height: 951, displayShortSide: 669, turns: .wideOnly, lastWide: last, upsideDown: upsideDown)
    }

    @Test func theTurnFollowsTheLastWideWayAndTheTallWay() {
        #expect(turn(last: .left, upsideDown: false) == .left)  // run4 turn-left-tall: right
        #expect(turn(last: .left, upsideDown: true) == .right)  // run4 turn-right-tall: was left, 180 off
        #expect(turn(last: .right, upsideDown: false) == .right)
        #expect(turn(last: .right, upsideDown: true) == .left)
    }

    @Test func aChangeOfOnlyTheTallWayAtTheSameSizeIsSeen() {
        var t = InnerTurnTracker()
        _ = t.update(width: 951, height: 669, displayShortSide: 669, turns: .wideOnly, wideWay: .left)
        _ = t.update(width: 669, height: 951, displayShortSide: 669, turns: .wideOnly, wideWay: .none, upsideDown: false)
        #expect(t.turn == .left)
        let line = t.update(width: 669, height: 951, displayShortSide: 669, turns: .wideOnly, wideWay: .none, upsideDown: true)
        #expect(t.turn == .right)
        #expect(line == "inner turned: right, window 669 x 951, tall upside down")
    }

    @Test func theLogLineNamesTheTallWay() {
        var t = InnerTurnTracker()
        _ = t.update(width: 951, height: 669, displayShortSide: 669, turns: .wideOnly, wideWay: .left)
        #expect(t.update(width: 669, height: 951, displayShortSide: 669, turns: .wideOnly, wideWay: .none, upsideDown: false)
                == "inner turned: left, window 669 x 951, tall portrait")
    }
}
