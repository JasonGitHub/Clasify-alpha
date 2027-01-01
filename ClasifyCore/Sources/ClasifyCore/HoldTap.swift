/// CLA-466 (Jason's card "Tap move + words", 18:12 JST 01-01): the words that two taps in a row on
/// the hold switch show. A tap never changes hold; only a slide does.
enum HoldTap {
    /// The second tap comes at most this long after the first.
    static let pair = 2.0

    static func words(hold: Bool) -> String { "Slide the Hold switch to \(hold ? "enable" : "disable") controls" }
}

extension ReducerRun {
    /// A tap on the switch. The second in a row shows the words as a normal toast, and the count
    /// starts again.
    @inline(never) mutating func applyHoldTap() {
        guard s.features.holdSwitch else { return }
        if let first = s.holdTapAt, now - first <= HoldTap.pair {
            s.holdTapAt = nil
            toast(HoldTap.words(hold: s.hold))
        } else {
            s.holdTapAt = now
        }
    }

    /// A slide on the switch began: the words go at once, and the count starts again.
    @inline(never) mutating func applyHoldSlide() {
        s.holdTapAt = nil
        let words = [HoldTap.words(hold: false), HoldTap.words(hold: true)]
        if words.contains(s.toast) { s.toast = ""; s.toastUntil = 0 }
        if words.contains(s.heldToast) { s.heldToast = "" }
    }
}
