/// iPhone Duo (CTO 12-23): the shape that the app sends for its window's shape. The inner
/// display held wide (`.wide`) shows the inner album screen only once its skin ships; until
/// then the app sends `.tall` for it. iOS also gives the app 951 x 669 points for about 3 s on
/// the way to the background (Simulator run 51116913662).
extension PhoneScreen {
    /// On since the inner album screen's skin ships (#1184: the app may turn, `PhoneOrientation`).
    /// Off, the app stays upright and sends `.wide` as `.tall`.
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
}
