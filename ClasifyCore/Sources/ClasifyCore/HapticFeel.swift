/// The iPhone's taps for each Haptics level (Designer 3's haptics-test-build-spec.md, Jason 👍
/// 00:48 JST 12-19, a test build: Medium and Strong are first guesses to tune on his phone).
/// `PhoneHaptics` plays these with UIKit's feedback generators. Light is today's taps, call for
/// call (Jason 00:50 JST 12-19: today's taps are already soft); Off has none.
public enum HapticFeel: Equatable, Sendable {
    /// `UISelectionFeedbackGenerator.selectionChanged()`.
    case selection
    /// `UIImpactFeedbackGenerator(style:)`, then `impactOccurred(intensity:)`, or
    /// `impactOccurred()` when the intensity is nil.
    case impact(Style, Double?)

    /// `UIImpactFeedbackGenerator.FeedbackStyle`, with no UIKit here.
    public enum Style: Sendable, CaseIterable {
        case light, medium, heavy, rigid
    }

    /// What taps: a wheel step or a cover tick, a press or a finger down on the wheel (CLA-249),
    /// the wheel's lift, and Now Playing's shuffle and repeat icons (CLA-311).
    public enum Event: Sendable, CaseIterable {
        case tick, press, lift, icon
    }

    /// The tap the iPhone plays for a skin's input before the store gets it (`PhoneModel.send`),
    /// on `state` as the input comes at `now` (the store's clock): a press of the center button or of the ring, a tap on Now
    /// Playing's cover (CLA-257), and Now Playing's shuffle and repeat icons (CLA-311). #1240
    /// (Designer 2, as the front): on the album screen, the presses too: the middle cover (it
    /// opens), a tap beside the page or on the cover (it closes), a song row, the bar's keys and
    /// its song. Nil: no tap here. A cover or a wheel step taps in the store's `onFlowTick` and
    /// `onWheelStep` (also a tap on a side cover of the album screen); a held MENU or center taps
    /// in their own steps (CLA-278, #809).
    public static func inputEvent(_ action: Action, in state: AppState, at now: Double) -> Event? {
        if state.holdMutes(action) { return nil }  // CLA-461: with hold on only a press on the wheel
        switch action {
        case .select, .menu, .play, .next, .prev, .nowCoverTap: return .press
        case .toggleShuffle, .cycleRepeat: return .icon  // light (Jason 09:34 JST 12-15)
        default: break
        }
        guard state.innerShows else { return nil }
        switch action {
        case .flowTap(let index): return index == state.innerMiddle(at: now) ? .press : nil  // it opens
        case .albumClose, .songTap, .barPlay, .barSongTap, .transport: return .press
        default: return nil
        }
    }

    /// The tap for `event` at `level`, or nil for none.
    public static func feel(_ event: Event, at level: HapticsLevel) -> HapticFeel? {
        switch (level, event) {
        case (.off, _): nil
        // Today's taps (Jason 12-12 to 12-15): the selection tick, the medium press, the lift
        // at half, the light icon tap.
        case (.light, .tick): .selection
        case (.light, .press): .impact(.medium, nil)
        case (.light, .lift): .impact(.medium, 0.5)
        case (.light, .icon): .impact(.light, nil)
        // Jason "Ok" 00:52 JST 12-19 (CTO thread): firmer than today; to tune on his phone.
        case (.medium, .tick): .impact(.rigid, 0.6)
        case (.medium, .press): .impact(.heavy, 1.0)
        case (.medium, .lift): .impact(.heavy, 0.5)
        case (.medium, .icon): .impact(.medium, 0.8)
        case (.strong, .tick): .impact(.rigid, 1.0)
        case (.strong, .press): .impact(.heavy, 1.0)
        case (.strong, .lift): .impact(.heavy, 0.65)
        case (.strong, .icon): .impact(.medium, 1.0)
        }
    }
}
