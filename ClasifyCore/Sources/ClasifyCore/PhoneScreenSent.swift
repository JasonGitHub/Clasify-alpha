/// iPhone Duo (CTO 12-23): the shape that the app sends for its window's shape. The inner
/// display held wide (`.wide`) shows the inner album screen only once its skin ships; until
/// then the app sends `.tall` for it. iOS also gives the app 951 x 669 points for about 3 s on
/// the way to the background (Simulator run 51116913662).
extension PhoneScreen {
    /// Off until the inner album screen's skin ships (Builder 1's app PR turns it on).
    public static let innerScreenShown = false

    /// `shape` as the app sends it: `.wide` is sent as `.tall` while the inner screen is off.
    public static func sent(_ shape: PhoneScreen, innerScreenShown: Bool = innerScreenShown) -> PhoneScreen {
        shape == .wide && !innerScreenShown ? .tall : shape
    }
}
