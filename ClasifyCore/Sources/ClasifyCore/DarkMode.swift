/// The iPhone's Dark Mode setting (Jason's build OK 20:59 JST 12-26, Designer 3's
/// dark-mode-build-spec.md): Auto follows the iPhone's Light or Dark Mode, On is the Dark look,
/// Off the White one. Everyone starts on Auto (Jason "ok" 21:01 JST 12-26).
public enum DarkMode: String, CaseIterable, Sendable {
    case auto = "Auto", on = "On", off = "Off"
    /// The next value in the row's order, then back to Auto.
    public var next: DarkMode {
        switch self {
        case .auto: .on
        case .on: .off
        case .off: .auto
        }
    }
}

extension AppState {
    /// The look the screens draw, for an iPhone in Dark Mode (`systemDark`) or in Light Mode. The
    /// skin asks with what it reads at that moment, so a change shows in the same frame.
    /// With `Features.darkMode` off, and on the Mac: the Color setting, as before.
    public func screenLook(systemDark: Bool) -> ScreenGlass {
        guard features.darkMode else { return screenGlass }
        if firstRunStaysWhite { return .white }
        switch darkMode {
        case .auto: return systemDark ? .dark : .white
        case .on: return .dark
        case .off: return .white
        }
    }

    /// The look that the app sends to the lock screen card, with the iPhone's look as the app last
    /// saw it in front (`.systemLook`). Jason "Card changes a little later" 21:19 JST 12-26: on
    /// Auto the card keeps the old look until myPod is in front again.
    public var cardLook: ScreenGlass { screenLook(systemDark: systemDark) }

    /// The play log's line for the look: fixed words only. Log only.
    public var lookLine: String {
        "look: \(cardLook.rawValue) (Dark Mode \(darkMode.rawValue), iPhone \(systemDark ? "dark" : "light"))"
    }

    /// The first run has no dark drawing, so it stays White until its own screens fade out. Then
    /// "Can't reach", Try Again and "Access is off" follow the setting (Designer 3, 21:20 JST 12-26).
    var firstRunStaysWhite: Bool { top.screen == .hello || (!setupDone && !firstRun.exited) }
}

extension Settings {
    /// The Color setting (White or Blue) has no row with Dark Mode: its saved value is removed at launch.
    static func dropOldLook(in store: any SettingsStore, _ features: Features) {
        guard features.darkMode, store.string(forKey: Key.screenGlass) != nil else { return }
        store.set(nil, forKey: Key.screenGlass)
    }
}

extension ReducerRun {
    /// `.systemLook`: the iPhone's own look, taken only while the app is in front: iOS takes the app
    /// switcher's pictures in both looks as an app leaves, so a report from then can be wrong. The
    /// app sends it again after `.appActive`. Out of `applySession`, as `applyScreenShape`.
    @inline(never) mutating func applySystemLook() {
        guard case .systemLook(let dark) = action, s.platform == .phone, s.appFront else { return }
        s.systemDark = dark
    }
}
