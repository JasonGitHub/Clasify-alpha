/// iPhone idle to Now Playing (Jason's OK 01:56 JST 12-14, no CLA number yet): while a song
/// plays, after `idleNowAfter` seconds with no input, Now Playing opens over the screen that
/// shows, with the built way there (a push, or from Cover Flow and its song panel the built
/// cover fly). MENU goes back to the same screen and row. The phone only
/// (`Features.idleToNowPlaying`).
extension AppState {
    /// Seconds with no input before Now Playing opens by itself.
    public static let idleNowAfter = 10.0

    /// The jump is due now: playing, no input for `idleNowAfter`, and a screen under the main
    /// menu that is not Now Playing, a message, a loading or failed list, a cover tap or a
    /// start that waits. Setup, sign-in and message screens never have the main menu under them.
    public func idleNowDue(at now: Double) -> Bool {
        // A start that waits for a read (Codex on #798: Play on an unread Cover Flow album keeps
        // `startOnCovers` with no loading list) or Cover Flow's wait for the playlist list: the
        // jump would drop the wait's result. It comes after them.
        guard features.idleToNowPlaying, isPlaying, current != nil, coverTap == nil,
            !startOnCovers, startToken == nil, shuffleToken == nil, coverFlowHoldAt == nil,
            now >= lastInputAt + Self.idleNowAfter, stack.first?.screen == .main,
            !top.loading, !top.error else { return false }
        switch top.screen {
        case .main, .playlists, .albums, .tracks, .settings, .about, .coverFlow, .albumPanel, .licenses, .license, .artists:
            return true
        // Now Playing itself, setup, sign-in, messages, Search (the Mac's) and the paid flow.
        case .now, .login, .auth, .confirm, .hello, .color, .spotifyApp, .yourMusic, .pickBody, .loginFailed, .loggedIn,
            .premium, .pickMusic, .accessOff, .betaSoon, .betaEnded, .betaNew, .activate, .activation, .noSongs, .search,
            .noMail, .pay:
            return false
        }
    }
}

extension Action {
    /// The person's own input, which restarts the idle time to Now Playing. Every case is
    /// listed, with no `default`, so a new action must choose (CTO on the idle plan). Not
    /// input: timers, reads, engine reports, the iPhone's side buttons (`volumeReported`) and
    /// a song that starts by itself.
    public var isUserInput: Bool {
        switch self {
        case .wheel, .select, .menu, .play, .next, .prev, .transport, .toggleShuffle, .cycleRepeat, .nowCoverTap,
            .searchType, .searchDelete, .menuBarClick, .closeWindow, .deviceTurned, .view3D, .openKey:
            return true
        case .nowCoverFly, .tick, .playlistsLoaded, .tracksLoaded, .artistsLoaded, .readFailed, .playlistsRefreshed,
            .tracksRefreshed, .artistsRefreshed, .artTracksRead, .activated, .libraryStale, .coversRemembered, .launch,
            .spotifyAppFound, .readProgress, .authDone, .restored, .notPremium, .offline, .batteryChanged, .mailFailed,
            .expire, .accountChanged, .reset, .position, .trackEnded, .trackChanged, .volumeReported, .trackRead, .adopted,
            .playbackFailed, .loadFailed, .libraryWords, .catalogPlays, .accessDenied, .betaBuild, .latestBeta, .activation,
            .loginCarriesActivate, .joinFailed, .signedOutOfMyPod, .storeOwned, .purchaseEnded, .checkActivation, .arrived,
            .controlLost, .controlBack, .outsideMusic, .note, .used, .appStarted, .libraryCounted, .willQuit, .daySend,
            .inputUsed, .window, .analyticsOn, .hintsTrial, .appProblems:
            return false
        }
    }
}
