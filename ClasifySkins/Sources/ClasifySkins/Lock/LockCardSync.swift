import Foundation

/// CLA-312 (build 110 log, 17:06:27 JST 12-16): iOS can drop a lock card update that the app sends
/// in the background (no error: `Activity.update` returns at once). The app then held the new
/// content as sent, so it never sent again and the card stayed on the old song. When the app
/// comes to the front, a card that differs from what the app last sent gets ONE new send; after
/// it, the normal rule (send on a change) holds again, so the resend cannot loop.
public struct LockCardSync: Sendable {
    private var resend = false

    public init() {}

    /// The app came to the front: `card` is the content the activity holds (nil: no card),
    /// `sent` the content the app last sent (nil: nothing sent). `sentSmall`: the last send went
    /// without its thumbnail (CLA-312 part 2 test), so the full content goes once now.
    public mutating func front(card: LockCardContent?, sent: LockCardContent?, sentSmall: Bool = false, at now: Date) {
        guard let card, let sent else { resend = false; return }
        resend = sentSmall || LockCardContent.differs(card, sent, at: now)
    }

    // MARK: CLA-312 part 2: a TEST of the size cause (Jason "try it", 22:18 JST 12-16)
    //
    // Build 109 and 110: every update that the app sent by itself in the background carried the
    // inline thumbnail (~2.5 KB) and never landed; the background updates that landed were small
    // (~240 bytes) and came from a lock card press. This test sends the app's own background
    // updates without the thumbnail, to tell "size" from "press". The phone card draws the sharp
    // cover file; the watch and CarPlay draw only the thumbnail, so they show the notes
    // placeholder until the next full send. TO TAKE IT OUT: set
    // `PhoneLockActivity.smallInBackground` to false (or delete it and `form`).

    /// Which content an update sends.
    public enum Form: String, Sendable { case full, small }

    /// A press this recent (ms) counts as the cause of the send: it stays full.
    public static let pressWindowMs = 3000

    /// "small" only for a send the app makes by itself in the background: not active, no lock card
    /// press in the last `pressWindowMs`, not the front resend, and a sharp cover file named (with
    /// no file the thumbnail is the card's only cover). Every other send is "full".
    public static func form(active: Bool, pressMs: Int?, resend: Bool, coverFile: Bool) -> Form {
        let pressed = pressMs.map { $0 <= pressWindowMs } ?? false
        return !active && !pressed && !resend && coverFile ? .small : .full
    }

    /// Whether the next update must send even with nothing new; true only once for each front.
    public mutating func takeResend() -> Bool {
        defer { resend = false }
        return resend
    }
}
