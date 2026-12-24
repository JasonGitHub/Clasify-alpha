import Testing
@testable import ClasifyCore

/// iPhone Duo outer display (Jason's BUILD OK 01:00 JST 12-23): the app's window shape. A short
/// display draws the 4:3 screen, and its two-line lists show the Mac's 5 rows, not the phone's 6.
@Suite struct PhoneScreenTests {
    /// Sizes in points that must stay tall: every iPhone (insets.md of 12-22, plus older sizes),
    /// the Duo's inner display and parts of it, and the iPhone-size windows an iPad gives an
    /// iPhone app.
    static let tall: [(Double, Double)] = [
        (320, 568), (375, 667), (414, 736),  // SE 1st gen, SE 2nd/3rd gen, 8 Plus
        (375, 812), (390, 844), (393, 852), (402, 874), (414, 896), (420, 912),
        (428, 926), (430, 932), (440, 956),  // 13 mini to 18 Pro Max, Air
        (669, 951), (334, 951), (223, 951), (446, 951),  // Duo inner: whole, half, a third, two thirds
        (0, 0),  // no size yet
    ]

    @Test func onlyAShortDisplayIsShort() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyAShortDisplayIsShort") }

        for (width, height) in Self.tall {
            #expect(PhoneScreen.shape(width: width, height: height) == .tall, "\(width) x \(height)")
        }
        // The Duo's outer display, and sizes near it.
        for (width, height) in [(466.0, 678.0), (460, 670), (480, 700), (500, 760)] {
            #expect(PhoneScreen.shape(width: width, height: height) == .short, "\(width) x \(height)")
        }
    }

    /// The phone on a song list of 8 songs (Focus), with no bar.
    func phoneFocus() -> AppState {
        var s = mainMenu()
        s.platform = .phone
        send(&s, openFocus(1))
        #expect(s.top.screen == .tracks(playlist: "focus") && s.shownRows == 6)
        return s
    }

    @Test func aShortDisplayShowsFiveTwoLineRowsOnThePhone() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aShortDisplayShowsFiveTwoLineRowsOnThePhone") }

        var s = phoneFocus()
        let effects = send(&s, .screenShape(.short))
        #expect(s.phoneScreen == .short && s.features.twoLineRows == 5 && s.shownRows == 5)
        #expect(effects.isEmpty && !Action.screenShape(.short).isUserInput)  // not a touch: the idle wait goes on
        s.stack = [Frame(screen: .main), Frame(screen: .albums)]
        #expect(s.shownRows == 5)
        s.stack = [Frame(screen: .main), Frame(screen: .playlists)]
        #expect(s.shownRows == visibleRows)  // one-line lists keep 9
        send(&s, .screenShape(.tall))
        #expect(s.phoneScreen == .tall && s.features.twoLineRows == 6)
    }

    @Test func aFoldWithTheListScrolledPastRowFiveKeepsTheSelectionInView() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFoldWithTheListScrolledPastRowFiveKeepsTheSelectionInView") }

        var s = phoneFocus()
        send(&s, .wheel(5), now: 101)
        #expect(s.top.sel == 5 && s.top.off == 0)  // the 6th row shows
        send(&s, .screenShape(.short), now: 102)
        #expect(s.top.sel == 5 && s.top.off == 1)  // now the 5th that shows
        send(&s, .wheel(2), now: 103)
        #expect(s.top.sel == 7 && s.top.off == 3)
        send(&s, .screenShape(.tall), now: 104)
        #expect(s.top.sel == 7 && s.top.off == 3)  // still in view: no jump
        send(&s, .wheel(-9), now: 105)
        #expect(s.top.sel == 0 && s.top.off == 0)
    }

    @Test func aFoldClampsTheListsUnderTheTopScreenToo() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFoldClampsTheListsUnderTheTopScreenToo") }

        var s = phoneFocus()
        send(&s, .wheel(5), now: 101)
        send(&s, .select, now: 102)  // plays: Now Playing over the list
        #expect(s.top.screen == .now && s.stack[s.stack.count - 2].off == 0)
        send(&s, .screenShape(.short), now: 103)
        #expect(s.stack[s.stack.count - 2].sel == 5 && s.stack[s.stack.count - 2].off == 1)
        send(&s, .menu, now: 104)
        #expect(s.top.sel == 5 && s.top.off == 1)
    }

    @Test func aFoldOnCoverFlowChangesNothingThere() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFoldOnCoverFlowChangesNothingThere") }

        var s = mainMenu()
        s.platform = .phone
        s.stack = [Frame(screen: .main), Frame(screen: .coverFlow)]
        s.top.sel = 3
        let before = s
        send(&s, .screenShape(.short))
        #expect(s.top == before.top && s.stack.count == 2 && s.navSeq == before.navSeq)
        s.stack.append(Frame(screen: .albumPanel(album: "a")))
        #expect(s.shownRows == panelRows)  // the song panel keeps its rows
    }

    @Test func aFoldDuringAPushDoesNotSlideAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFoldDuringAPushDoesNotSlideAgain") }

        var s = mainMenu()
        s.platform = .phone
        send(&s, .wheel(1), .select, now: 101)  // Playlists slides in
        let seq = s.navSeq, forward = s.navForward
        send(&s, .screenShape(.short), now: 101.1)  // while it moves
        #expect(s.navSeq == seq && s.navForward == forward && s.top.screen == .playlists)
    }

    @Test func theSameShapeAgainChangesNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSameShapeAgainChangesNothing") }

        var s = phoneFocus()
        send(&s, .screenShape(.short))
        let before = s
        #expect(send(&s, .screenShape(.short)).isEmpty)
        #expect(s.phoneScreen == .short && s.stack == before.stack && s.navSeq == before.navSeq && s.settings == before.settings)
        var tall = phoneFocus()
        let tallBefore = tall
        #expect(send(&tall, .screenShape(.tall)).isEmpty)
        #expect(tall.phoneScreen == .tall && tall.stack == tallBefore.stack && tall.navSeq == tallBefore.navSeq)
    }

    @Test func theMacIgnoresIt() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacIgnoresIt") }

        var s = mainMenu()
        send(&s, openFocus(1))
        let before = s
        send(&s, .screenShape(.short))
        #expect(s.phoneScreen == .tall && s.stack == before.stack && s.shownRows == 5 && s.features.twoLineRows == 5)
    }

    @Test func aResetKeepsTheShape() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aResetKeepsTheShape") }

        var s = phoneFocus()
        send(&s, .screenShape(.short), .reset)
        #expect(s.phoneScreen == .short && s.features.twoLineRows == 5)
    }

    @MainActor @Test func theShapeIsNeverSaved() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theShapeIsNeverSaved") }

        let saved = FakeSettings()
        let store = Store(player: FakePlayer(), library: FakeLibrary(), settings: saved, platform: .phone)
        let (values, writes) = (saved.values, saved.writes)
        store.send(.screenShape(.short))
        #expect(store.state.phoneScreen == .short)
        #expect(saved.values == values && saved.writes == writes)
        // A new launch starts tall: the app sends the shape again.
        #expect(Store(player: FakePlayer(), library: FakeLibrary(), settings: saved, platform: .phone).state.phoneScreen == .tall)
    }
}
