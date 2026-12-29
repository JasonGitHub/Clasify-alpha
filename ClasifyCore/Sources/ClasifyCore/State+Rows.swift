import Foundation

/// Tech debt row 1 (12-26): moved unchanged from `State.swift`. The menus: the top frame, the rows each screen shows, the half screens and Settings.
extension AppState {
    public var top: Frame {
        get { stack[stack.count - 1] }
        set { stack[stack.count - 1] = newValue }
    }

    /// CLA-257: the song's row in an album's song panel: by its ID, else by its title and artist
    /// (a playlist's copy of a song can have another ID than the album's).
    func panelRow(of song: Track, in album: String) -> Int? {
        let songs = tracks(in: album)
        return songs.firstIndex { $0.id == song.id } ?? songs.firstIndex { $0.title == song.title && $0.artist == song.artist }
    }

    /// The list rows that show at once: `visibleRows`, or `Features.twoLineRows` for the taller
    /// two-line song and album rows (`trackRows` for Activation's).
    public var shownRows: Int { shownRows(on: top.screen) }

    /// `shownRows` of `screen`, also when another screen is over it.
    func shownRows(on screen: Screen) -> Int {
        switch screen {
        case .tracks, .albums: return features.twoLineRows  // two-line rows: 5 on the Mac, 6 on the iPhone
        case .activation: return trackRows  // card BF.2: Activation's row
        case .search: return searchRows  // card CS
        case .albumPanel: return panelRows
        default: return visibleRows
        }
    }

    /// The selected row of the main menu, or nil on another screen.
    public var mainRow: Row? {
        guard top.screen == .main else { return nil }
        let rows = rows(for: top)
        return rows.indices.contains(top.sel) ? rows[top.sel] : nil
    }

    /// The screen is a half screen: a list pane on the left half with the covers on its right: the
    /// main menu, Playlists, Artists (CLA-222), Albums and an artist's albums (CLA-406).
    public func isHalf(_ screen: Screen) -> Bool {
        screen == .main || screen == .playlists || screen == .artists || screen == .albums || screen.artistOfAlbums != nil
    }

    /// The selected row of a half screen, whose covers show. Nil on other screens, and while
    /// the list has no rows.
    public var halfRow: Row? {
        guard isHalf(top.screen) else { return nil }
        let rows = rows(for: top)
        return rows.indices.contains(top.sel) ? rows[top.sel] : nil
    }

    /// This platform has Spotify: not the phone, not the store app.
    var hasSpotify: Bool { features.services.contains(.spotify) }

    /// The way to another service from Apple Music's dead ends: "Use Spotify" on the Mac, "Pick
    /// Your Music" in the store app (On This Mac), none on the phone.
    var otherService: [Row] { hasSpotify ? [.useSpotify] : features.serviceChoice ? [.pickYourMusic] : [] }

    /// The Settings rows. CLA-196: Body above Color, only with `bodyOn`.
    /// CLA-365: the Settings row Offline Mode, right after Repeat (the seam that CLA-373's
    /// grouped list uses too). The phone only.
    var offlineModeRows: [Row] { features.offlineMode ? [.offlineMode] : [] }

    var settingsRows: [Row] {
        if features.settingsGroups { return groupedSettingsRows }
        var rows: [Row] = features.serviceChoice ? [.service] : []
        rows += [.shuffle, .repeatMode]  // CLA-219: no Album Art row
        rows += offlineModeRows  // CLA-365 (CTO, CLA-373 groups): right after Repeat
        if words.songsScopeRow { rows.append(.songsScope) }  // CLA-223: after Repeat
        if words.coverFlowPlaylists { rows.append(.coverFlowShows) }  // CLA-220: where Album Art was
        if words.artistShowsRow && catalogPlays { rows.append(.artistShows) }  // CLA-259: after Cover Flow
        if bodyOn { rows.append(.body) }
        if features.colorChoice { rows.append(.deviceColor) }  // the phone is always black
        if features.brightness { rows.append(.brightness) }  // CLA-360: after Screen, before Screen On
        if features.keepScreenOn { rows.append(.keepScreenOn) }  // CLA-226: after Screen
        rows.append(.clicker)
        if features.lockScreen { rows.append(.lockScreen) }  // CLA-224
        if features.audioBadge { rows.append(.audioQuality) }  // CLA-272: after Lock Screen
        if features.menuBar { rows.append(.menuBar) }
        rows.append(.about)
        // Paid flow (Jason 17:25 JST 12-07): a launch build has Sign in / Sign out, no Log out.
        // CLA-275: no Log out row on the iPhone.
        if launchBuild { rows.append(activated ? .signOut : .signIn) } else if service != .local && features.settingsLogOut { rows.append(.logOut) }
        return rows
    }

    public func rows(for frame: Frame) -> [Row] {
        switch frame.screen {
        case .login: restoring ? [] : [.logIn]
        case .main:
            (current == nil ? [] : [.nowPlaying])
                + (words.libraryRows
                    ? [.coverFlow, .playlists, .artists, .albums, .songs, .shuffleSongs]  // card BN
                    : [.coverFlow, .playlists, .artists, .albums, .likedSongs, .shuffleSongs])  // CLA-195
                + (searchOn && features.search ? [.search] : []) + [.settings]  // CLA-183, card CS; CLA-202
        case .playlists:
            // Card BN: Favorite Songs first. Card CR: none On This Mac, whose read has no favorites.
            // CLA-365: offline, Favorite Songs shows unless its read songs hold no downloaded one.
            (words.libraryRows && service != .local && (!downloadedOnly || !loadedTracks.contains(Playlist.likedSongsID)
                || !tracks(in: Playlist.likedSongsID).isEmpty) ? [.playlist(Playlist.likedSongsID)] : [])
                + library.filter { !Playlist.isHidden($0.id) && showsOffline(playlist: $0.id) }.map { .playlist($0.id) }  // CLA-365
        case .artists: shownArtists.map { .artist($0.id) }  // CLA-250 step E; CLA-365
        case .albums: albums.map { .album($0.id) }
        case .artistAlbums(let id): [.artistSongs(id)] + (artistAlbums(id) ?? []).map { .album($0.id) }  // CLA-406
        case .coverFlow: coverFlowAlbums.map { .album($0.id) }  // CLA-220: a playlist's row has its ID
        case .tracks(let pl), .albumPanel(let pl): tracks(in: pl).map { .track($0.id) }
        // No Skin row: 1.0 has only the Pocket skin. Dark and Aqua come later (design doc).
        // CLA-174: no Now Playing Bar row; the saved setting still shows the bar.
        // Card CR: On This Mac has no account, so no Log out.
        // CLA-202: the phone has one service and no menu bar icon.
        case .settings: settingsRows
        case .confirm: [.cancel, launchBuild ? .confirmSignOut : .confirmLogOut]
        case .color: shownBody.colors.map { .color($0) }
        case .pickBody: DeviceBody.allCases.map { .pickBody($0) }
        case .auth: [.openBrowser, .cancel]
        case .loginFailed: [.tryAgain, .cancel]
        case .spotifyApp: [.getSpotifyApp]
        // Card BM, change 259: Apple Music has "Use Spotify" in place of "Log out".
        // The store app has no Spotify: "Pick Your Music" in its place (Codex on #634), so On This Mac stays reachable.
        case .premium: [.checkPremium, .getPremium] + (service == .spotify ? [.premiumLogOut] : otherService)
        case .pickMusic:  // card CR: On This Mac is the third row. The store app: no Spotify row.
            ((appleMusicFirst ? [.appleMusic, .spotify] : [.spotify, .appleMusic]) + [.local])
                .filter { features.services.contains($0) }.map { .pickService($0) }
        case .accessOff: [.openPrivacy] + otherService  // CLA-202
        case .noSongs: [.checkLibrary, .pickYourMusic]  // card CR
        case .search: searchResults.map(Row.init)  // CLA-183
        case .betaSoon, .betaNew: [.getNewBeta, .later]
        case .activate:  // card BW
            switch activateStep {
            case .join: [.openActivate]
            case .browserOpen: [.openActivateAgain, .cancelActivate]
            case .checkMail: [.sendAgain, .useAnotherEmail]
            case .stopped: [.checkMail, .sendAgain, .useAnotherEmail]
            case .confirmed: []  // a press goes on to Your Music
            case .full, .off: [.checkMail]
            case .mailBusy, .offline: [.tryActivateAgain]
            }
        case .betaEnded: [.getNewBeta, .quit]
        case .licenses: License.all.indices.map { .license($0) }
        case .activation: [.activatedAs]
        case .about, .now, .hello, .yourMusic, .loggedIn, .license, .pay, .nowLoading, .brightness, .bodyColor: []
        case .settingsGroup(let group): rows(in: group)  // CLA-373
        case .bodies: BodyBuild.allCases.map { .build($0) }  // CLA-408
        case .customBody: [.customShell, .customWheel, .customTextMode] + (custom.text == nil ? [] : [.customText])
        }
    }

    /// CLA-373: the iPhone's top Settings list: Shuffle, Repeat, Offline Mode (`offlineModeRows`),
    /// the groups that have a row to show, Lock Screen, About. Sign in / Sign out as the flat list.
    var groupedSettingsRows: [Row] {
        var list: [Row] = [.shuffle, .repeatMode] + offlineModeRows
        for group in SettingsGroup.allCases where !rows(in: group).isEmpty {
            if group == .wheel && features.bodyBuild { list.append(.bodies) }  // CLA-408: right above Wheel
            list.append(.settingsGroup(group))
        }
        if features.lockScreen { list.append(.lockScreen) }  // CLA-224
        list.append(.about)
        if launchBuild { list.append(activated ? .signOut : .signIn) }
        return list
    }

    /// CLA-373: one group's rows, each behind the switch it had in the flat list.
    func rows(in group: SettingsGroup) -> [Row] {
        var rows: [Row] = []
        switch group {
        case .music:  // Library, Artists, Cover Flow, Audio Quality
            if words.songsScopeRow { rows.append(.songsScope) }  // CLA-223
            if words.artistShowsRow && catalogPlays { rows.append(.artistShows) }  // CLA-259
            if words.coverFlowPlaylists { rows.append(.coverFlowShows) }  // CLA-220
            if features.audioBadge { rows.append(.audioQuality) }  // CLA-272
        case .screen:  // Dark Mode, Brightness, Stay On (Screen On)
            if features.darkMode { rows.append(.darkMode) }
            if features.brightness { rows.append(.brightness) }  // CLA-360
            if features.keepScreenOn { rows.append(.keepScreenOn) }  // CLA-226
        case .wheel:  // Color (the wheel's color), Clicker, Haptics
            if features.wheelColor && !features.bodyBuild { rows.append(.wheelColor) }  // CLA-408: Body has the color
            rows.append(.clicker)
            if features.haptics { rows.append(.haptics) }
        }
        return rows
    }

    /// `letterJump` in albums, as on Cover Flow.
    static func letterJump(from i: Int, by step: Int, in albums: [Album]) -> Int {
        letterJump(from: i, by: step, in: LetterList(albums))
    }
    /// The first item of the next letter (`step` 1) or of the previous one (`step` -1) from index
    /// `i` of `list`, which is in A to Z order. On the last letter it stays, and on the first
    /// letter it goes to the first item. It makes the letters from `i` out to that item only
    /// (#1473: a list can have 10,000 songs).
    static func letterJump(from i: Int, by step: Int, in list: LetterList) -> Int {
        func start(_ j: Int) -> Int {  // the first item of the letter at j
            let letter = list.letter(j)
            var j = j
            while j > 0 && list.letter(j - 1) == letter { j -= 1 }
            return j
        }
        if step > 0 {
            let letter = list.letter(i)
            return (i + 1..<max(list.count, i + 1)).first { list.letter($0) != letter } ?? i
        }
        let here = start(i)
        return here > 0 ? start(here - 1) : 0
    }

    /// The artists that Artists shows (CLA-365: offline, only those with downloaded songs).
    var shownArtists: [Playlist] { artistRows.filter { showsOffline(artist: $0) } }

    /// #1473: the list on top when a fast wheel turn jumps by letter in it: Artists, Albums or
    /// Songs. Else nil. Its letter comes from the name that the list sorts by: Artists and Songs
    /// leave out "The" (`Playlist.byName`), Albums does not.
    var letterList: LetterList? {
        guard features.letterLists else { return nil }
        switch top.screen {
        case .artists:
            let artists = shownArtists
            return LetterList(count: artists.count) { Album.letter(Playlist.dropThe(artists[$0].name)) }
        case .albums: return LetterList(albums)
        case .tracks(let id) where id == Playlist.songsID || id == Playlist.allSongsID:
            let songs = tracks(in: id)
            return LetterList(count: songs.count) { Album.letter(Playlist.dropThe(songs[$0].title)) }
        default: return nil
        }
    }

    /// #1473: the big letter that Artists, Albums or Songs shows during a fast turn: the letter of
    /// the selected row. Nil when it is hidden. Cover Flow's: `coverFlowLetter`.
    public var listLetter: String? {
        guard letterUntil > 0, let list = letterList, (0..<list.count).contains(top.sel) else { return nil }
        return list.letter(top.sel)
    }
}

/// #1473: a list in A to Z order, with the letter of its item at an index.
struct LetterList {
    let count: Int
    let letter: (Int) -> String

    init(count: Int, letter: @escaping (Int) -> String) { (self.count, self.letter) = (count, letter) }
    /// Albums, and Cover Flow's covers.
    init(_ albums: [Album]) { self.init(count: albums.count) { Album.letter(albums[$0].name) } }
}
