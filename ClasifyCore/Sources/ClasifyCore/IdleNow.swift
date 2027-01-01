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
        // Codex on #798: Play on an unread Cover Flow album waits for its read with no loading
        // list (`startOnCovers`), and Cover Flow can wait for the playlist list
        // (`coverFlowHoldAt`); the jump would drop their result, so it comes after them. Neither
        // stays set: the read's answer (also a failed one), any input or a sign out ends the
        // first, `coverFlowHoldLimit` the second. A list start or shuffle that waits has its
        // loading list on top, which `top.loading` covers.
        guard features.idleToNowPlaying, isPlaying, current != nil, coverTap == nil,
            !startOnCovers, coverFlowHoldAt == nil,
            now >= lastInputAt + Self.idleNowAfter, stack.first?.screen == .main,
            !innerShows,  // #1170: the inner display never changes the outer's screens (plan F2)
            !top.loading, !top.error else { return false }
        switch top.screen {
        case .main, .playlists, .albums, .tracks, .settings, .about, .coverFlow, .albumPanel, .licenses, .license, .artists, .brightness,
            .settingsGroup, .artistAlbums, .bodies, .customBody, .bodyColor:
            return true
        // Now Playing itself, setup, sign-in, messages, Search (the Mac's) and the paid flow.
        case .now, .login, .auth, .confirm, .hello, .color, .spotifyApp, .yourMusic, .pickBody, .loginFailed, .loggedIn,
            .premium, .pickMusic, .accessOff, .betaSoon, .betaEnded, .betaNew, .activate, .activation, .noSongs, .search,
            .pay, .nowLoading:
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
        case .wheel, .select, .menu, .holdHome, .holdCenter, .play, .next, .prev, .transport, .toggleShuffle, .cycleRepeat, .nowCoverTap,
            .flowDrag, .flowLift, .flowTap, .wheelFollow, .wheelFollowEnd, .albumClose, .pageDrag, .pageLift, .songTap, .barPlay, .barSongTap, .openMusicApp, .openSettings,
            .lineDrag, .lineLift,
            .searchType, .searchDelete, .menuBarClick, .closeWindow, .deviceTurned, .view3D, .openKey, .setHold:
            return true
        case .nowCoverFly, .tick, .playlistsLoaded, .tracksLoaded, .artistsLoaded, .readFailed, .playlistsRefreshed,
            .tracksRefreshed, .artistsRefreshed, .artTracksRead, .activated, .libraryStale, .coversRemembered, .coverIDsRemembered, .coversFound, .launch,
            .spotifyAppFound, .readProgress, .authDone, .restored, .notPremium, .offline, .networkPath, .downloadedRead, .batteryChanged,
            .expire, .accountChanged, .screenShape, .systemLook, .reset, .position, .trackEnded, .trackChanged, .volumeReported, .audioBadge, .libraryAddEnded, .libraryAddStarted, .trackRead, .resumeRead, .adopted,
            .playbackFailed, .loadFailed, .libraryWords, .catalogPlays, .accessDenied, .betaBuild, .latestBeta, .activation,
            .loginCarriesActivate, .joinFailed, .signedOutOfMyPod, .storeOwned, .purchaseEnded, .checkActivation, .arrived,
            .controlLost, .controlBack, .outsideMusic, .note, .used, .appStarted, .libraryCounted, .firstRunCovers, .firstRunMenuCoversLoaded, .willQuit, .daySend,
            .inputUsed, .window, .analyticsOn, .hintsTrial, .appProblems, .wake, .touchDown, .lockedTouch, .holdTap, .holdSlide, .appInactive, .appActive, .appFirstGot, .flowStep, .lineCancel,
            .wheelThumb:  // it comes with the turn's own action
            return false
        }
    }
}

extension Action {
    /// #1170: the wheel's and the buttons' actions, which the Duo inner display's album screen
    /// does not have. While it shows they do nothing, so no screen of the outer display moves
    /// unseen. The lock card's keys (`.transport`) and Shuffle and Repeat still act.
    var innerDrops: Bool {
        switch self {
        case .wheel, .select, .menu, .play, .next, .prev, .holdHome, .holdCenter, .nowCoverTap, .nowCoverFly,
            .wheelFollow, .wheelFollowEnd, .wheelThumb, .searchType, .searchDelete: true
        default: false
        }
    }
}
