import ClasifyCore
import Observation
import SwiftUI
import UIKit

/// #1267 way B (CTO GO 19:20 JST 12-24): on the Duo's inner display, iOS may give a tall window
/// although the app asks wide only. The app then still shows the album screen (`PhoneScreen.sent`
/// with `turns`), drawn turned a quarter turn (`InnerTurn`), the way the device was last held
/// wide, so the picture stays fixed to the device. One play log line per change.
@MainActor @Observable final class InnerTurnState {
    static let shared = InnerTurnState()

    /// How the album screen is drawn now.
    private(set) var turn: InnerTurn = .none
    /// The window's whole size (safe area included), for the turned frame.
    private(set) var size: CGSize = .zero
    /// The last wide way iOS gave the window (`.left` for `landscapeLeft`, `.right` for
    /// `landscapeRight`), `.none` before the first.
    @ObservationIgnored private var lastWide: InnerTurn = .none

    /// A new window size, or a new turning rule, on `scene`'s display.
    func update(size: CGSize, scene: UIWindowScene?, turns: PhoneTurns, displayShortSide side: Double) {
        if size.width > size.height, let way = scene?.effectiveGeometry.interfaceOrientation {
            if way == .landscapeLeft { lastWide = .left } else if way == .landscapeRight { lastWide = .right }
        }
        let new = InnerTurn.of(width: Double(size.width), height: Double(size.height), displayShortSide: side,
                               turns: turns, lastWide: lastWide)
        if new != .none || turn != .none { self.size = size }
        guard new != turn else { return }
        turn = new
        PlayLog.shared.add(new.line(width: Double(size.width), height: Double(size.height)))
    }
}

/// #1267 way B: lays the album screen out at the wide size and turns it into the tall window,
/// centered on the whole window. Not turned, it changes nothing (the same views, so no state is lost).
/// SwiftUI hit-tests through `rotationEffect`, so a finger's local place is the turned screen's
/// own (`InnerTurn.contentPoint` is the same mapping, tested in Core).
struct InnerTurnFrame: ViewModifier {
    let turn: InnerTurn
    let size: CGSize

    func body(content: Content) -> some View {
        let turned = turn != .none
        content
            .frame(width: turned ? size.height : nil, height: turned ? size.width : nil)
            .rotationEffect(.degrees(turn.degrees))
            .frame(width: turned ? size.width : nil, height: turned ? size.height : nil)
            .ignoresSafeArea(turned ? .all : [])
    }
}
