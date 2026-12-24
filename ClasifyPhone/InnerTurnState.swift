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
    /// The turn kept from size to size (Core, tested): the last wide way, and no repeat for the same size.
    @ObservationIgnored private var tracker = InnerTurnTracker()

    /// A window size, or a new turning rule, on `scene`'s display. Its size comes from the
    /// reader on the whole window (`PhoneDevice`), never from inside the turned frame.
    func update(size: CGSize, scene: UIWindowScene?, turns: PhoneTurns, displayShortSide side: Double) {
        let line = tracker.update(width: Double(size.width), height: Double(size.height), displayShortSide: side,
                                  turns: turns, wideWay: Self.wideWay(scene),
                                  upsideDown: scene?.effectiveGeometry.interfaceOrientation == .portraitUpsideDown)
        if tracker.turn != .none, self.size != size { self.size = size }
        if tracker.turn != turn { turn = tracker.turn }
        if let line { PlayLog.shared.add(line) }
    }

    /// The way iOS shows a wide window: `.left` for `landscapeLeft`, `.right` for `landscapeRight`.
    static func wideWay(_ scene: UIWindowScene?) -> InnerTurn {
        switch scene?.effectiveGeometry.interfaceOrientation {
        case .landscapeLeft: return .left
        case .landscapeRight: return .right
        default: return .none
        }
    }

    /// The scene's way in the log's words.
    static func wayWord(_ scene: UIWindowScene?) -> String {
        switch scene?.effectiveGeometry.interfaceOrientation {
        case .portrait: return "portrait"
        case .portraitUpsideDown: return "upside down"
        case .landscapeLeft: return "landscapeLeft"
        case .landscapeRight: return "landscapeRight"
        default: return "way unknown"
        }
    }
}
