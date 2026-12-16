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
    /// `sent` the content the app last sent (nil: nothing sent).
    public mutating func front(card: LockCardContent?, sent: LockCardContent?, at now: Date) {
        guard let card, let sent else { resend = false; return }
        resend = LockCardContent.differs(card, sent, at: now)
    }

    /// Whether the next update must send even with nothing new; true only once for each front.
    public mutating func takeResend() -> Bool {
        defer { resend = false }
        return resend
    }
}
