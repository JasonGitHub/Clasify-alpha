import Foundation

/// Tech debt row 1 (12-26): moved unchanged from `State.swift`. First-time hints and the tour.
extension AppState {
    /// When `.tick` next moves the hint on: its tip shows, or it ends. 0 when nothing is due: no
    /// hint, or a tour tip that shows (it waits for its press). Like every deadline that `.tick`
    /// ends, the app's ticker must check it, or `.tick` never comes.
    public var hintDue: Double {
        guard let hint else { return tourPlace && toast.isEmpty ? tourShowAt : 0 }  // a tour hint waits to show
        if hint.isTour { return hintTip ? 0 : hintAt + Self.tourTipAfter }
        return hintAt + Self.hintTipAfter + (hintTip ? Self.hintTipTime : 0)
    }

    /// When the tip of the hint that shows starts to fade in.
    public var hintTipAt: Double {
        guard let hint, hint.isTour else { return hintAt + Self.hintTipAfter }
        return glowsFirst(hint) ? hintAt + Self.tourTipAfter : hintAt
    }

    /// The tour hint glows first and its words come `tourTipAfter` later: Play, and the menu
    /// bar hint with its device label (card CE look A, the default since Jason's OK at 16:23
    /// JST 11-21).
    public func glowsFirst(_ hint: Hint?) -> Bool {
        hint == .tourPlay || hint == .tourMenuBar
    }

    /// The hint that shows has a look on the device: a wheel label glow or words. The menu bar
    /// hint glows in the menu bar, and its words show on the device (card CE look A).
    public var hintOnDevice: Bool {
        guard let hint else { return false }
        return hint.onDevice || hint == .tourMenuBar
    }

    /// The tour step that runs, also while it waits to show: the first one not done. `hint` is
    /// that step while it shows. nil when no tour runs.
    public var tour: Hint? {
        tourOn ? tourSteps.first(where: { !hintsDone.contains($0) }) : nil
    }

    /// The tour's steps in order. CLA-163, card CE.1: with the hints trial on, the turn hint
    /// comes after MENU, and the menu bar hint comes last, only while the Menu Bar setting is
    /// on (389). Jason 00:32 JST 11-21: the turn hint first, then the menu bar hint.
    public var tourSteps: [Hint] {
        guard hintsTrial else { return [.tourPlay, .tourNext, .tourMenu] }
        let f = features  // CLA-202: no turn and no menu bar step on the phone
        return [.tourPlay, .tourNext, .tourMenu] + (f.views3D ? [.tourTurn] : []) + (menuBar && f.menuBar ? [.tourMenuBar] : [])
    }

    /// The tour step is on its screen: Play on the main menu, Next and MENU on Now Playing
    /// with the time bar row. A scrub, shuffle or repeat bar needs that row, as for the BA hints.
    public var tourPlace: Bool {
        // Not while a ⌘ turn holds the device (Codex on #375): the next hint waits for the landing.
        // Not on the Duo inner album screen (Designer 2, 12-23): no hints or tour tips there.
        guard let tour, setupDone, signedIn, stack.first?.screen == .main, !deviceTurned, !innerShows else { return false }
        if tour == .tourMenuBar { return true }  // the icon glows over any screen
        if tour == .tourTurn { return top.screen != .about }  // under the device; About turns it its own way
        return tour == .tourPlay ? top.screen == .main : top.screen == .now && current != nil && nowMode == .volume
    }

    /// When the waiting tour hint shows. Play glows first and its words come `tourTipAfter`
    /// later, so they show after `tourRest` like the words of Next and MENU. Next and MENU
    /// also wait for the volume bar to hide. The menu bar hint's device label (card CE look A)
    /// waits for a Shuffle or Repeat slider to hide (Codex on #377).
    public var tourShowAt: Double {
        if tour == .tourMenuBar {
            return max(tourRestAt + Self.tourRest, overlayUntil) - Self.tourTipAfter
        }
        return glowsFirst(tour) ? tourRestAt + Self.tourRest - Self.tourTipAfter : max(tourRestAt + Self.tourRest, overlayUntil)
    }
}
