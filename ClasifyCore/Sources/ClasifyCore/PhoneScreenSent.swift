/// iPhone Duo (CTO 12-23): the shape that the app sends for its window's shape. The inner
/// display held wide (`.wide`) shows the inner album screen only once its skin ships; until
/// then the app sends `.tall` for it. iOS also gives the app 951 x 669 points for about 3 s on
/// the way to the background (Simulator run 51116913662).
extension PhoneScreen {
    /// On since the inner album screen's skin shipped (first build, Jason's go 12:55 JST 12-23).
    /// Off, the app stays upright (`turns` is false, #1184) and sends `.wide` as `.tall`.
    public static let innerScreenShown = true

    /// `shape` as the app sends it: `.wide` is sent as `.tall` while the inner screen is off.
    public static func sent(_ shape: PhoneScreen, innerScreenShown: Bool = innerScreenShown) -> PhoneScreen {
        shape == .wide && !innerScreenShown ? .tall : shape
    }

    /// #1184: `shape` as the app sends it from a display whose short side is `displayShortSide`
    /// points. A wide window on the Duo's outer display (iOS gives 951 x 669 there for about 3 s
    /// on the way to the background) is that display's own shape, `.short`: the outer display
    /// never shows the album screen and never turns.
    public static func sent(_ shape: PhoneScreen, displayShortSide side: Double,
                            innerScreenShown: Bool = innerScreenShown) -> PhoneScreen {
        if shape == .wide && side >= phoneMaxSide && side < innerMinSide { return .short }
        return sent(shape, innerScreenShown: innerScreenShown)
    }

    /// #1293 (Jason's BUILD OK 15:55 JST 12-24): a window wider than high on the Duo's outer display
    /// (short side from `phoneMaxSide` up to `innerMinSide`). Once the black cover is on
    /// (`foldCoverStarts`), it stays while this holds, and the front screen fades in upright once
    /// the window is tall (`PhoneFoldCover`). Phones and the inner display never hold it.
    public static func foldCovered(width: Double, height: Double, displayShortSide side: Double) -> Bool {
        width > height && side >= phoneMaxSide && side < innerMinSide
    }

    /// #1293: the cover starts only for a close seen in front: the scene is in the foreground
    /// (`inFront`: active, or inactive as a close may pass through), and the wide
    /// window on the outer display came straight from the inner display (`fromShortSide`, the
    /// display of the size before). CTO 12-24: the outer display also gives a wide window for
    /// about 3 s on the way to the background; that one comes from the outer display itself, so
    /// the front screen never goes black when the person leaves.
    public static func foldCoverStarts(width: Double, height: Double, displayShortSide side: Double,
                                       fromShortSide from: Double, inFront: Bool) -> Bool {
        inFront && foldCovered(width: width, height: height, displayShortSide: side)
            && from >= innerMinSide && from < iPadMinSide
    }

    /// #1293 (CTO 12-24): the longest time the cover stays on. The outer display's mask is upright
    /// (`SidewaysMask`), so iOS turns the window tall and that ends the cover; if no tall size
    /// comes in this time, the front screen is shown anyway, so it can never stay black.
    public static let foldCoverLimit = 2.0

    /// Whether the cover has been on for `foldCoverLimit` or longer (`PhoneFoldCover` then shows
    /// the front screen, with a log line).
    public static func foldCoverExpired(hiddenFor seconds: Double) -> Bool {
        seconds >= foldCoverLimit
    }

    /// #1184: whether the app may turn away from upright (`PhoneOrientation`): the album screen is
    /// shipped, may show here, and the display is a phone's or the Duo's inner one (`SidewaysMask`).
    public static func turns(sidewaysAllowed: Bool, displayShortSide side: Double,
                             innerScreenShown: Bool = innerScreenShown) -> Bool {
        turning(sidewaysAllowed: sidewaysAllowed, displayShortSide: side, innerScreenShown: innerScreenShown) != .upright
    }

    /// #1267 (Jason's BUILD OK 02:30 JST 12-24): which ways the app may turn. The Duo's inner
    /// display (short side `innerMinSide` up to `iPadMinSide`) with the album screen allowed turns
    /// only wide, so the open Duo always shows the album screen, on its side if held upright.
    /// Phones and iPads turn as before (`any`); the Duo's outer display, and any display where the
    /// album screen may not show, stays upright.
    /// #1265: `holdsWide` (`AppState.innerHoldsWide`): the inner display shows its welcome or
    /// Access Is Off look, so it turns only wide too; anywhere else these states stay upright.
    public static func turning(sidewaysAllowed: Bool, holdsWide: Bool = false, displayShortSide side: Double,
                               innerScreenShown: Bool = innerScreenShown) -> PhoneTurns {
        guard innerScreenShown else { return .upright }
        let inner = side >= innerMinSide && side < iPadMinSide
        if inner && (sidewaysAllowed || holdsWide) { return .wideOnly }
        return SidewaysMask.allows(sidewaysAllowed, displayShortSide: side) ? .any : .upright
    }

    /// #1267: every iPad display is at least this wide on its short side (744, the iPad mini). An
    /// iPad running the iPhone app keeps turning every way (CTO 12-24: Jason's OK is for the Duo).
    public static let iPadMinSide = 744.0
}

/// #1267: which ways the app may turn (`PhoneScreen.turning`).
public enum PhoneTurns: Equatable, Sendable {
    /// Upright only (iOS `.portrait`).
    case upright
    /// Upright and both sides (iOS `.allButUpsideDown`).
    case any
    /// Only the display's wide ways: the album screen shows however the Duo is held.
    case wideOnly

    /// The iOS orientation mask for this answer, on a display whose native size is wider than high
    /// (`nativeWide`) or not. iOS names the ways by the display's native size: on a display that is
    /// natively wide, "portrait" is the wide way, so `wideOnly` asks for portrait there and for
    /// both landscapes on a natively tall one. Which one the Duo's inner display is, only the
    /// Simulator shows (the log line names it).
    public func mask(nativeWide: Bool) -> PhoneMask {
        switch self {
        case .upright: return .portrait
        case .any: return .allButUpsideDown
        case .wideOnly: return nativeWide ? .portrait : .landscape
        }
    }

    /// Fixed words for the play log.
    public var word: String {
        switch self {
        case .upright: return "not allowed"
        case .any: return "allowed"
        case .wideOnly: return "wide only"
        }
    }
}

/// #1267: the iOS orientation masks the app uses, without UIKit (the app maps them).
public enum PhoneMask: String, Equatable, Sendable {
    case portrait, landscape, allButUpsideDown
}
