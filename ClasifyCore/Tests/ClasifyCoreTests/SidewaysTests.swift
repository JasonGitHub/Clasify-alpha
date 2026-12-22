import Testing
@testable import ClasifyCore

/// #1184 (Jason's BUILD OK 02:40 JST 12-23): an iPhone on its side shows the touch album screen
/// of the Duo's inner display. The shape rule, when the app may turn, and the turn itself.
@Suite struct SidewaysTests {
    /// Every iPhone size of insets.md (and older ones), upright.
    static let phones: [(Double, Double)] = [
        (320, 568), (375, 667), (414, 736), (375, 812), (390, 844), (393, 852), (402, 874),
        (414, 896), (420, 912), (428, 926), (430, 932), (440, 956),
    ]

    @Test func everyIPhoneOnItsSideIsWideAndUprightStaysTall() {
        for (width, height) in Self.phones {
            #expect(PhoneScreen.shape(width: width, height: height) == .tall, "\(width) x \(height)")
            #expect(PhoneScreen.shape(width: height, height: width) == .wide, "\(height) x \(width)")
        }
        // Any phone window wider than high, up to 440 high, is wide; 441 high is not, unless the Duo's inner.
        #expect(PhoneScreen.shape(width: 500, height: 440) == .wide)
        #expect(PhoneScreen.shape(width: 500, height: 441) != .wide)
        #expect(PhoneScreen.shape(width: 440, height: 440) != .wide)  // square: not wider than high
        // The Duo: outer upright short, outer on its side not wide; inner upright tall, held wide wide.
        #expect(PhoneScreen.shape(width: 466, height: 678) == .short)
        #expect(PhoneScreen.shape(width: 678, height: 466) != .wide)
        #expect(PhoneScreen.shape(width: 669, height: 951) == .tall)
        #expect(PhoneScreen.shape(width: 951, height: 669) == .wide)
        // An iPad's iPhone windows: upright tall, turned wide (Jason 02:50 JST 12-23: they turn too).
        for (width, height) in [(375.0, 667.0), (414, 896)] {
            #expect(PhoneScreen.shape(width: width, height: height) == .tall)
            #expect(PhoneScreen.shape(width: height, height: width) == .wide)
        }
        #expect(PhoneScreen.shape(width: 0, height: 0) == .tall)  // no size yet
        #expect(PhoneScreen.sideMaxHeight == 440)
    }

    /// States on a wide window: the mask and the screen never disagree.
    static func states() -> [(String, AppState)] {
        var list: [(String, AppState)] = [("albums", InnerAlbumsTests.wide()), ("no albums", InnerAlbumsTests.wide([]))]
        var loading = InnerAlbumsTests.wide(); loading.loadedTracks = []; list.append(("loading", loading))
        var mac = InnerAlbumsTests.wide(); mac.platform = .mac; list.append(("mac", mac))
        var spotify = InnerAlbumsTests.wide(); spotify.service = .spotify; list.append(("spotify", spotify))
        var firstRun = InnerAlbumsTests.wide(); firstRun.setupDone = false; list.append(("first run", firstRun))
        for screen in [Screen.hello, .color, .yourMusic, .login] {
            var s = InnerAlbumsTests.wide(); s.setupDone = false; s.stack = [Frame(screen: screen)]
            list.append(("first run \(screen)", s))
        }
        var signedOut = InnerAlbumsTests.wide(); signedOut.signedIn = false; list.append(("signed out", signedOut))
        for screen in AppState.innerHides {
            var s = InnerAlbumsTests.wide(); s.stack.append(Frame(screen: screen)); list.append(("\(screen)", s))
        }
        var settings = InnerAlbumsTests.wide(); settings.stack.append(Frame(screen: .settings)); list.append(("settings", settings))
        return list
    }

    @Test func theMaskAndTheScreenShareOneRule() {
        for (name, s) in Self.states() {
            #expect(s.sidewaysAllowed == (s.innerLook != .today), "\(name)")
            if !SidewaysMask.allows(s.sidewaysAllowed, displayShortSide: 440) { #expect(s.innerLook == .today, "\(name)") }
        }
        // Allowed: Apple Music set up, also while loading or with no albums, and under Settings.
        let allowed = Set(Self.states().filter { $0.1.sidewaysAllowed }.map { $0.0 })
        #expect(allowed == ["albums", "no albums", "loading", "settings"])
        // Upright, the rule still says whether it may turn; the screen is today's.
        let upright = InnerAlbumsTests.apple()
        #expect(upright.sidewaysAllowed && upright.innerLook == .today)
    }

    @Test func onlyTheDuosOuterDisplayNeverTurns() {
        // Display short sides in points: phones, an iPad's iPhone window, the Duo's outer and inner.
        for side in [320.0, 375, 402, 414, 440] { #expect(SidewaysMask.allows(true, displayShortSide: side), "\(side)") }
        #expect(!SidewaysMask.allows(true, displayShortSide: 466))  // the Duo's outer display
        #expect(SidewaysMask.allows(true, displayShortSide: 669))  // the Duo's inner display
        // An iPad running the iPhone app: if it sees the iPad's own display, every iPad is 744 or more.
        for side in [744.0, 820, 834, 1024] { #expect(SidewaysMask.allows(true, displayShortSide: side), "\(side)") }
        for side in [0.0, 375, 466, 669] { #expect(!SidewaysMask.allows(false, displayShortSide: side)) }
        #expect(!SidewaysMask.allows(true, displayShortSide: 0))  // no display yet
        #expect(PhoneScreen.phoneMaxSide == 450 && PhoneScreen.innerMinSide == PhoneScreen.wideMinHeight)
    }

    @Test func theOuterDisplaysMomentaryWideWindowDoesNotTurnTheApp() {
        // Builder 4's log: on the Duo's outer display, iOS gives the app a 951 x 669 window for
        // about 3 s on the way to the background. The window's shape is wide, but the display is
        // the outer one, so the mask stays upright (the app does not send that shape: #1177).
        #expect(PhoneScreen.shape(width: 951, height: 669) == .wide)
        #expect(!SidewaysMask.allows(InnerAlbumsTests.wide().sidewaysAllowed, displayShortSide: 466))
    }

    @Test func turningTheIPhoneIsAFold() {
        var s = InnerAlbumsTests.apple()
        s.coverFlowAlbum = s.coverFlowAlbums[4].id
        let before = s.stack
        send(&s, .screenShape(PhoneScreen.shape(width: 956, height: 440)))
        #expect(s.phoneScreen == .wide && s.innerLook == .albums)
        #expect(s.inner.middle == s.coverFlowAlbums[4].id && !s.inner.open)  // F1: the last Cover Flow album
        #expect(s.stack == before)  // the upright screens stay as they were
        send(&s, .screenShape(PhoneScreen.shape(width: 440, height: 956)))
        #expect(s.phoneScreen == .tall && s.innerLook == .today && s.stack == before)  // F2
    }
}
