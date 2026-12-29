/// #1491 (Jason "build it in the next Dev version" 20:50 JST 12-29, Designer 2's mock "New"): the
/// iPhone's rule while the big letter shows, in Artists, Albums, Songs and Cover Flow. One letter
/// per `stepsPerLetter` wheel steps, with one click; the step between moves nothing. The letters
/// stay while the thumb turns, also slowly, and end after `rest` seconds of rest, or `lift`
/// seconds after the thumb's lift. At the last letter the wheel goes on through its items.
/// Nil in `Features` on the Mac: there the letter works as before (`letterTime`).
public struct LetterThumb: Equatable, Sendable {
    public var stepsPerLetter = 2
    public var rest = 0.5
    public var lift = 0.35

    /// The thumb moved when it is this many degrees from its last mark, so a resting thumb's
    /// small shakes do not count.
    public static let degrees = 4.0
    /// At most one mark per this many seconds, so a fast turn does not redraw the screen on each
    /// of its touch events. The letter then ends at most this much early.
    public static let markGap = 0.05
    /// Whether the turn, now at `angle` degrees and `since` seconds after its last mark, is a move.
    public static func moved(to angle: Double, from mark: Double, since: Double) -> Bool {
        abs(angle - mark) >= degrees && since >= markGap
    }

    /// What the thumb did on the wheel (`Action.wheelThumb`): it touched, it turned `degrees`, or it lifted.
    public enum Touch: Equatable, Sendable, CaseIterable { case down, moved, lifted }
}

extension AppState {
    /// The big letter shows and the thumb keeps it: the wheel then sends `.wheelThumb`.
    public var lettersFollowThumb: Bool { features.letterThumb != nil && letterUntil > 0 }

    /// The steps toward the next letter: + forward, - back, 0 just after a letter.
    var letterSteps: Int {
        get { flowBox.value.letterSteps }
        set { flowBox.value.letterSteps = newValue }
    }
}

extension ReducerRun {
    /// The thumb on the wheel while the letter shows: when the letter ends.
    @inline(never) mutating func applyWheelThumb(_ touch: LetterThumb.Touch) {
        guard let thumb = s.features.letterThumb, s.letterUntil > 0 else { return }
        if now > s.letterUntil { s.letterUntil = 0; return }  // before its tick
        s.letterUntil = now + (touch == .lifted ? thumb.lift : thumb.rest)
    }

    /// Where one wheel step in direction `sign` goes from item `sel` while the letter shows. Nil
    /// on the iPhone when there is no letter further on: the step scrolls as without the letter.
    mutating func letterStep(_ sign: Int, from sel: Int, in list: LetterList) -> Int? {
        guard let thumb = s.features.letterThumb else { return AppState.letterJump(from: sel, by: sign, in: list) }
        // The list is in letter order, so its last item tells whether another letter comes.
        guard sign > 0 ? list.letter(list.count - 1) != list.letter(sel) : sel > 0 else { s.letterSteps = 0; return nil }
        // A step the other way starts the count again.
        s.letterSteps = s.letterSteps.signum() == sign ? s.letterSteps + sign : sign
        guard abs(s.letterSteps) >= thumb.stepsPerLetter else { return sel }
        s.letterSteps = 0
        return AppState.letterJump(from: sel, by: sign, in: list)
    }
}

/// The exact end of the letter on the iPhone: the app's timer loop runs every 250 ms, too coarse
/// for 0.35 s. One wait at a time, for `letterUntil`; then a normal `.tick`. None is left once
/// the letter has ended (also by another screen, a log out or a reset).
@MainActor final class LetterEnd {
    private(set) var wait: Task<Void, Never>?
    private var until = 0.0

    private func left(_ store: Store?) -> Double? { store.map { until - $0.env.now() } }

    /// After each change of `letterUntil`.
    func follow(_ store: Store) {
        let end = store.state.lettersFollowThumb ? store.state.letterUntil : 0
        guard end > 0 else {
            wait?.cancel()
            (wait, until) = (nil, 0)
            return
        }
        // A later end: the wait that runs goes on for the rest of the time when it wakes.
        if wait != nil && end >= until { return }
        wait?.cancel()
        until = end
        let sleep = store.env.sleep
        wait = Task { [weak self, weak store] in
            while let left = self?.left(store) {
                await sleep(max(left, 0) + 0.001)
                guard !Task.isCancelled, let self, let store else { return }
                let end = store.state.letterUntil
                if end > self.until { self.until = end; continue }
                self.wait = nil
                if store.state.tickDue(at: store.env.now()) { store.send(.tick) }
                return
            }
        }
    }
}
