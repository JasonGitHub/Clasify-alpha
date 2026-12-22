/// iPhone Duo outer display (Jason's BUILD OK 01:00 JST 12-23): the phone's display shape. A
/// short display (the Duo's outer display, 466 x 678 points) draws the iPod's 4:3 screen with
/// the Mac's 5 two-line rows. The app reads its window size and sends `.screenShape`. Not saved.
/// #1170 (Jason's BUILD OK 01:07 JST 12-23): `wide` is the Duo's inner display held wide (951 x
/// 669 points): the touch album screen (`InnerAlbums`). Held upright it is tall, as today.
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

    /// The shape of a portrait window `width` x `height` points.
    public static func shape(width: Double, height: Double) -> PhoneScreen {
        if width >= wideMinWidth && height >= wideMinHeight && width > height { return .wide }
        return width > 0 && width < shortMaxWidth && height < shortMaxShape * width ? .short : .tall
    }
}
