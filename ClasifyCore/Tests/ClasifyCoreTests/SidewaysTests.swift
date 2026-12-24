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
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) everyIPhoneOnItsSideIsWideAndUprightStaysTall") }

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

    /// States on a wide window: the mask and the screen never disagree. Each state is made in its
    /// own call, so a test frame holds one `AppState` at a time, and with the window's shape set
    /// directly, not through the unfold's `reduce` (357 KB deep on macOS), which the rule does not
    /// need. Making all of them as locals of one frame, each through that `reduce`, went 552 KB
    /// deep on macOS, past the 512 KB of a test thread (signal 10, #1192 run 51146213422).
    static let states: [(String, @Sendable () -> AppState)] = {
        func wide(_ names: [String] = tenAlbums, _ change: @escaping @Sendable (inout AppState) -> Void) -> @Sendable () -> AppState {
            { var s = InnerAlbumsTests.apple(names); s.phoneScreen = .wide; change(&s); return s }
        }
        var list: [(String, @Sendable () -> AppState)] = [
            ("albums", wide { _ in }),
            ("no albums", wide([]) { _ in }),
            ("loading", wide { $0.loadedTracks = [] }),
            ("mac", wide { $0.platform = .mac }),
            ("spotify", wide { $0.service = .spotify }),
            ("first run", wide { $0.setupDone = false }),
            ("signed out", wide { $0.signedIn = false }),
            ("settings", wide { $0.stack.append(Frame(screen: .settings)) }),
            // #1265: setup done, access turned off (`.accessDenied` signs out, the stack starts there).
            ("access off", wide { $0.signedIn = false; $0.stack = [Frame(screen: .accessOff)] }),
        ]
        for screen in [Screen.hello, .color, .yourMusic, .login] {
            list.append(("first run \(screen)", wide { $0.setupDone = false; $0.stack = [Frame(screen: screen)] }))
        }
        for screen in AppState.innerHides {
            list.append(("\(screen)", wide { $0.stack.append(Frame(screen: screen)) }))
        }
        return list
    }()

    /// One state's rule check, in its own frame: whether the mask and the screen agree (a mask
    /// that says no always means today's screen), and whether the app may turn.
    static func rule(_ make: () -> AppState) -> (agree: Bool, allowed: Bool) {
        let s = make()
        // #1265: on the Duo's inner display the app turns (wide only) exactly when the screen is
        // the album screen's (its albums, or its welcome and Access Is Off looks); on a phone it
        // turns only for the album screen itself.
        let duo = PhoneScreen.turning(sidewaysAllowed: s.sidewaysAllowed, holdsWide: s.innerHoldsWide, displayShortSide: 669)
        let phone = PhoneScreen.turning(sidewaysAllowed: s.sidewaysAllowed, holdsWide: s.innerHoldsWide, displayShortSide: 440)
        let agree = (duo != .upright) == (s.innerLook != .today) && (phone == .any) == s.sidewaysAllowed
            && (s.innerLook == .welcome) == (s.innerHoldsWide && !s.setupDone)
        return (agree, s.sidewaysAllowed)
    }

    @Test func theMaskAndTheScreenShareOneRule() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMaskAndTheScreenShareOneRule") }

        var allowed: Set<String> = []
        for (name, make) in Self.states {
            let r = Self.rule(make)
            #expect(r.agree, "\(name)")
            if r.allowed { allowed.insert(name) }
        }
        // Allowed: Apple Music set up, also while loading or with no albums, and under Settings.
        #expect(allowed == ["albums", "no albums", "loading", "settings"])
        // Upright, the rule still says whether it may turn; the screen is today's.
        #expect(Self.uprightAllowedTodaysScreen())
    }

    static func uprightAllowedTodaysScreen() -> Bool {
        let upright = InnerAlbumsTests.apple()
        return upright.sidewaysAllowed && upright.innerLook == .today
    }

    /// The guard for the crash above: the rule check of every state stays under the stack limit
    /// of `ReducerStackTests` (400 KB on macOS; Linux prints only).
    @Test func theRuleCheckUsesLessStackThanATestThreadHas() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theRuleCheckUsesLessStackThanATestThreadHas") }

        let used = ReducerStackTests.highWater {
            for (_, make) in Self.states { _ = Self.rule(make) }
        }
        print("#1192 sideways rule check stack high-water: \(used / 1024) KB")
        #expect(used > 0)
        #if canImport(Darwin)
        #expect(used < 400 * 1024, "the rule check used \(used / 1024) KB of stack (limit 400 KB); a macOS test thread has 512 KB")
        #endif
    }

    /// The proof of the crash: the first version made every state as a local of one frame. Run on
    /// a thread of 8 MB, it prints how deep that went; over 512 KB is a crash on a macOS test thread.
    static func oneFrameStates() -> Int {
        var count = 0
        let albums = InnerAlbumsTests.wide(), noAlbums = InnerAlbumsTests.wide([])
        var loading = InnerAlbumsTests.wide(); loading.loadedTracks = []
        var mac = InnerAlbumsTests.wide(); mac.platform = .mac
        var spotify = InnerAlbumsTests.wide(); spotify.service = .spotify
        var firstRun = InnerAlbumsTests.wide(); firstRun.setupDone = false
        var signedOut = InnerAlbumsTests.wide(); signedOut.signedIn = false
        var settings = InnerAlbumsTests.wide(); settings.stack.append(Frame(screen: .settings))
        var hello = InnerAlbumsTests.wide(); hello.setupDone = false; hello.stack = [Frame(screen: .hello)]
        var color = InnerAlbumsTests.wide(); color.setupDone = false; color.stack = [Frame(screen: .color)]
        var yourMusic = InnerAlbumsTests.wide(); yourMusic.setupDone = false; yourMusic.stack = [Frame(screen: .yourMusic)]
        var login = InnerAlbumsTests.wide(); login.setupDone = false; login.stack = [Frame(screen: .login)]
        for s in [albums, noAlbums, loading, mac, spotify, firstRun, signedOut, settings, hello, color, yourMusic, login]
        where s.sidewaysAllowed { count += 1 }
        return count
    }

    @Test func manyStatesInOneFrameWentDeeperThanATestThread() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) manyStatesInOneFrameWentDeeperThanATestThread") }

        let used = ReducerStackTests.highWater(size: 8 << 20) { _ = Self.oneFrameStates() }
        print("#1192 one-frame states stack high-water: \(used / 1024) KB (a macOS test thread has 512 KB)")
        #expect(used > 0)
    }

    @Test func onlyTheDuosOuterDisplayNeverTurns() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyTheDuosOuterDisplayNeverTurns") }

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
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theOuterDisplaysMomentaryWideWindowDoesNotTurnTheApp") }

        // Builder 4's log: on the Duo's outer display, iOS gives the app a 951 x 669 window for
        // about 3 s on the way to the background. The window's shape is wide, but the display is
        // the outer one, so the mask stays upright (the app does not send that shape: #1177).
        #expect(PhoneScreen.shape(width: 951, height: 669) == .wide)
        #expect(!SidewaysMask.allows(InnerAlbumsTests.wide().sidewaysAllowed, displayShortSide: 466))
    }

    @Test func turningTheIPhoneIsAFold() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) turningTheIPhoneIsAFold") }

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
