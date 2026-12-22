/// iPhone Duo outer display (Jason's BUILD OK 01:00 JST 12-23): the phone's display shape. A
/// short display (the Duo's outer display, 466 x 678 points) draws the iPod's 4:3 screen with
/// the Mac's 5 two-line rows. The app reads its window size and sends `.screenShape`. Not saved.
public enum PhoneScreen: Equatable, Sendable {
    case tall, short

    /// The shape of a portrait window `width` x `height` points.
    public static func shape(width: Double, height: Double) -> PhoneScreen {
        .tall
    }
}
