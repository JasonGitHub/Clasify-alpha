/// iPhone Duo outer display (Jason's BUILD OK 01:00 JST 12-23): the phone's display shape. A
/// short display (the Duo's outer display, 466 x 678 points) draws the iPod's 4:3 screen with
/// the Mac's 5 two-line rows. The app reads its window size and sends `.screenShape`. Not saved.
/// #1170 (Jason's BUILD OK 01:07 JST 12-23): `wide` is the Duo's inner display held wide (951 x
/// 669 points): the touch album screen (`InnerAlbums`). Held upright it is tall, as today.
/// #1184 (Jason's BUILD OK 02:40 JST 12-23): an iPhone on its side is `wide` too: the same
/// screen, at the sizes `InnerLayout` picks from the window.
public enum PhoneScreen: Equatable, Sendable {
    case tall, short, wide

    /// A window at least this wide and this high, and wider than high, is the inner display held
    /// wide (951 x 669). Every iPhone is at most 440 wide, and at most 440 high on its side.
    public static let wideMinWidth = 800.0, wideMinHeight = 600.0

    /// A window narrower than this is a phone's, never the Duo's inner display (669 points).
    public static let shortMaxWidth = 600.0
    /// A window whose height is less than this times its width is short. Every iPhone is 1.78
    /// (SE) or more; the Duo's outer display is 678 / 466 = 1.455.
    public static let shortMaxShape = 1.6

    /// #1184: a window wider than high and at most this high is an iPhone on its side (956 x 440
    /// on the 17 Pro Max, 667 x 375 on the SE). The Duo's outer display on its side (678 x 466) is higher.
    public static let sideMaxHeight = 440.0

    /// The display sizes that decide whether the app may turn (`SidewaysMask`), by the short side
    /// of the display, which does not change when it turns: under `phoneMaxSide` a phone (every
    /// iPhone is at most 440), from `innerMinSide` the Duo's inner display (669); between them
    /// the Duo's outer display (466), which never turns.
    public static let phoneMaxSide = 450.0, innerMinSide = wideMinHeight

    /// The shape of a window `width` x `height` points.
    public static func shape(width: Double, height: Double) -> PhoneScreen {
        if width > height && height > 0 && (height <= sideMaxHeight || (width >= wideMinWidth && height >= wideMinHeight)) {
            return .wide
        }
        return width > 0 && width < shortMaxWidth && height < shortMaxShape * width ? .short : .tall
    }
}

/// #1184: whether the app may turn away from upright. The album screen may show
/// (`AppState.sidewaysAllowed`) and the display is a phone's or the Duo's inner one, by its short
/// side in points. The Duo's outer display stays upright, also when iOS gives a window of another
/// size there for a moment (Builder 4's log: 951 x 669 for ~3 s on the way to the background):
/// the display's size, not the window's, decides.
public enum SidewaysMask {
    public static func allows(_ sidewaysAllowed: Bool, displayShortSide side: Double) -> Bool {
        sidewaysAllowed && DisplayKind(shortSide: side).turns
    }
}

/// Which display the app is on, by the display's short side in points, which does not change
/// when it turns. One place for the size bounds (`PhoneScreen.phoneMaxSide`, `innerMinSide`,
/// `iPadMinSide`), which `SidewaysMask`, `PhoneScreen.turning`, `sent`, the fold cover and
/// `InnerTurn` all read.
public enum DisplayKind: Equatable, Sendable {
    /// No display known yet (short side 0 or less).
    case unknown
    /// A phone: short side under `phoneMaxSide` (every iPhone is at most 440).
    case phone
    /// The Duo's outer display (466): from `phoneMaxSide` up to `innerMinSide`. It never turns.
    case duoOuter
    /// The Duo's inner display (669): from `innerMinSide` up to `iPadMinSide`.
    case duoInner
    /// An iPad running the iPhone app: from `iPadMinSide` (744, the iPad mini).
    case iPad

    public init(shortSide side: Double) {
        if !(side > 0) { self = .unknown }  // also NaN, as the old `side > 0` checks
        else if side < PhoneScreen.phoneMaxSide { self = .phone }
        else if side < PhoneScreen.innerMinSide { self = .duoOuter }
        else if side < PhoneScreen.iPadMinSide { self = .duoInner }
        else { self = .iPad }
    }

    /// Whether the app may turn away from upright on this display at all (`SidewaysMask`).
    public var turns: Bool { self == .phone || self == .duoInner || self == .iPad }
}
