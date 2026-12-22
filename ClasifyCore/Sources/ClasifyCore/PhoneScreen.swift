/// iPhone Duo outer display (Jason's BUILD OK 01:00 JST 12-23): the phone's display shape. A
/// short display (the Duo's outer display, 466 x 678 points) draws the iPod's 4:3 screen with
/// the Mac's 5 two-line rows. The app reads its window size and sends `.screenShape`. Not saved.
public enum PhoneScreen: Equatable, Sendable {
    case tall, short

    /// A window narrower than this is a phone's, never the Duo's inner display (669 points).
    public static let shortMaxWidth = 600.0
    /// A window whose height is less than this times its width is short. Every iPhone is 1.78
    /// (SE) or more; the Duo's outer display is 678 / 466 = 1.455.
    public static let shortMaxShape = 1.6

    /// The shape of a portrait window `width` x `height` points.
    public static func shape(width: Double, height: Double) -> PhoneScreen {
        width > 0 && width < shortMaxWidth && height < shortMaxShape * width ? .short : .tall
    }
}
