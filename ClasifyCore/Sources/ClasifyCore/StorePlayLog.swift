import Foundation

/// CLA-230: what the Store writes to the play log (`playLog`): the iPhone's log, and on the Mac the
/// system log copy when the test flag `playlog.on` is set (#836).
extension Store {
    /// One line for each effect sent to the player, for the engine's reports, for a load that
    /// failed, for a new toast and for a change of the play settings.
    func logPlay(_ action: Action, from before: AppState, effects: [Effect], now: Double) {
        let log = playLog
        guard log.isOn else { return }
        switch action {
        case .trackChanged(let id, let playing, let gen): log.add("engine track \(id) playing \(playing) gen \(gen)")
        case .trackEnded(let gen): log.add("engine ended gen \(gen)")
        case .loadFailed(let message, let gen, let stopped): log.add("load failed gen \(gen)\(stopped ? ", old song stopped" : ""): \(message)")
        case .playbackFailed(let message, let gen): log.add("play failed gen \(gen): \(message)")
        case .readFailed(let token, let status): log.add("read failed token \(token) status \(status.map(String.init) ?? "-")")
        case .tick where state.top.screen == .now && before.top.screen != .now && state.stack.count == before.stack.count + 1:
            log.add("idle: Now Playing from \(before.top.screen.eventName)")
        case .resumeRead(_, let id, let tracks) where before.resumeBox.value.reading:  // CLA-331, no IDs
            let found = tracks?.contains { $0.id == id } ?? false
            log.add("resume spot: " + (state.resumePick != nil ? "found" : tracks == nil ? "read failed"
                : found ? "another song showed first" : "song gone"))
        case .libraryAddEnded(let result, let id) where before.addsRunning[id] == true && state.current?.track != id:
            log.add("library add: ended \(result) after the song changed, no toast")  // CLA-320 (d), no IDs
        case .listsRemembered(let lists):  // saved lists: counts only
            let shown = state.listsFromFile.count - before.listsFromFile.count
            log.add("saved lists: " + (state.savedListsBox.value.pending != nil ? "\(lists.listCount) lists wait for the login"
                : shown > 0 ? "\(shown) of \(lists.listCount) lists shown from the file, \(lists.songCount) songs" : "none used"))
        case .appFirstGot:  // #1360: fixed words, no date
            log.add(Founder.logLine(state.founderNow))
        case .accountChanged:  // CLA-269: the decision the reducer took
            log.add("account changed: " + (state.restoring && !before.restoring ? "lists and queue forgotten, reading again" : "nothing done"))
        default: break
        }
        // #1259 way B: an album that rested in the middle reads its songs early (no IDs).
        if before.inner.early == nil, state.inner.early != nil {
            log.add("album screen: songs read early, \(Int(((now - state.inner.movedAt) * 1000).rounded())) ms after the last strip move")
        }
        if state.savedListsDropped > before.savedListsDropped { log.add("saved lists: dropped, another account") }
        if case .launch = action { launchedAt = now; firstListLogged = false }
        if let line = firstListLine(now: now) { log.add(line) }
        for effect in effects {
            switch effect {
            case .load(let id, let context, let autoplay, let gen):
                // The row picked on the screen before the action: a select opens Now Playing first.
                log.add("send load track \(id) list \(context.map(Playlist.logName) ?? "-") row \(before.top.sel) on \(before.top.screen.eventName) autoplay \(autoplay) gen \(gen)")  // CLA-401: no list IDs
            case .loadAt(let id, let context, let at, let gen):  // CLA-331
                log.add("send load track \(id) list \(context.map(Playlist.logName) ?? "-") at \(at.map { "\(Int($0)) s" } ?? "0") autoplay true gen \(gen)")
            case .pause: log.add("send pause")
            case .resume: log.add("send play")
            case .stop: log.add("send stop")
            case .next(let gen): log.add("send next gen \(gen)")
            case .prev(let gen): log.add("send prev gen \(gen)")
            // A scrub seeks on each wheel step: the player logs the scrub's start and end (CLA-236).
            case .readResumeSong: log.add("resume spot: read start")  // CLA-331, no IDs
            case .setShuffle(let on): log.add("send shuffle \(on)")
            case .setRepeat(let mode): log.add("send repeat \(mode.rawValue)")
            default: break
            }
        }
        logReads(action, from: before, effects: effects, to: log)
        if let line = rereadLog.step(action, from: before, effects: effects, now: now) { log.add(line) }  // CLA-381
        if let line = Self.logHalfCovers(action, from: before, to: state, effects: effects, clock: halfCovers) { log.add(line) }  // CLA-399
        if !state.toast.isEmpty && state.toast != before.toast { log.add("toast \(state.toast)") }
        if state.settings.playValues != before.settings.playValues { log.add(state.settings.playValues) }
        for line in artLog.lines(from: before, to: state, now: now) { log.add(line) }  // CLA-334
        if let line = state.firstRun.readyLine(before: before.firstRun) { log.add(line) }  // covers flow
    }
}

extension Store {
    /// CLA-247: the quiet list reads (read-ahead, Search, covers) and Cover Flow's wait for the
    /// playlist list, so the play log's times show which read came when. Names only: a list that
    /// is not one of the main lists is "a playlist" or "an artist", never its ID.
    func logReads(_ action: Action, from before: AppState, effects: [Effect], to log: PlayLog) {
        for effect in effects {
            switch effect {
            case .readArtTracks(_, let id): log.add("quiet read start \(Self.listName(id))")
            case .refreshPlaylists: log.add("quiet read start playlist list")
            default: break
            }
        }
        switch action {
        case .artTracksRead(let token, let id, let tracks) where before.artReads[id] == token:
            log.add("quiet read done \(Self.listName(id)): " + (tracks.map { "\($0.count) songs" } ?? "failed"))
        case .playlistsRefreshed(let lists) where before.refreshing.contains(AppState.readKey(.playlists)):
            log.add("playlist list in: " + (lists.map { "\($0.count) playlists" } ?? "failed"))
        default: break
        }
        if state.coverFlowHoldAt != nil && before.coverFlowHoldAt == nil {
            let lists = state.coverFlowHoldForAll ? (state.playlistsLoaded ? "the All list" : "the playlist list and the All list") : "the playlist list"
            log.add("cover flow open waits for \(lists)")  // CLA-335: the All list too
        } else if state.top.screen == .coverFlow && before.top.screen != .coverFlow {
            let list = state.playlistsLoaded ? "read" : state.refreshing.contains(AppState.readKey(.playlists)) ? "reading" : "not read"
            log.add("cover flow open: playlists \(list)")
        }
        if before.coverFlowHoldAt != nil && state.coverFlowHoldAt == nil {
            let allIn = state.loadedTracks.contains(Playlist.allSongsID) && !before.loadedTracks.contains(Playlist.allSongsID)
            let why = allIn ? "all list in" : state.playlistsLoaded && !before.playlistsLoaded ? "playlists in"
                : action == .tick ? "time limit" : "read failed or left"
            log.add("cover flow wait ended: \(why)")
        }
        logCoverFlowList(action, from: before, to: log)
    }

    /// CLA-335: a read changed Cover Flow's list while it showed its covers, so the covers next to
    /// the middle can change with no touch. Counts only, no names.
    func logCoverFlowList(_ action: Action, from before: AppState, to log: PlayLog) {
        let from: String
        switch action {
        case .artTracksRead(_, let id, _): from = id == Playlist.allSongsID ? "all" : "reread"
        case .tracksRefreshed: from = "reread"
        case .playlistsRefreshed, .playlistsLoaded: from = "playlists"
        default: return
        }
        guard before.top.screen == .coverFlow, !before.top.loading, state.top.screen == .coverFlow, !state.top.loading
        else { return }
        let old = before.coverFlowAlbums, new = state.coverFlowAlbums
        guard old.map(\.id) != new.map(\.id) else { return }
        let middle = { (sel: Int, list: [Album]) in list.indices.contains(sel) ? list[sel].id : nil }
        let kept = middle(before.top.sel, old) == middle(state.top.sel, new)
        log.add("cover flow list: \(old.count) -> \(new.count) covers while open, middle \(kept ? "kept" : "moved"), from \(from)")
    }

    /// A list's name for the play log: the main lists by name, any other by its kind only.
    static func listName(_ id: String) -> String { Playlist.logName(id) }
}

extension Settings {
    /// CLA-230: the settings that change what plays, as one log line.
    public var playValues: String {
        "settings library \(songsScope.rawValue), cover flow \(coverFlowShows.rawValue), "
            + "shuffle \(shuffle), repeat \(repeatMode.rawValue)"
    }
}

extension Store {
    /// Saved lists, PR 3 (CTO point 3): once per launch, when the first list is in the store, how
    /// long after `.launch`, and whether it came from the file or from a read. Counts only.
    func firstListLine(now: Double) -> String? {
        guard state.savedListsUsed, !firstListLogged, let at = launchedAt,
              state.playlistsLoaded || !state.loadedTracks.isEmpty else { return nil }
        firstListLogged = true
        let ms = Int(((now - at) * 1000).rounded())
        return "saved lists: first list ready \(ms) ms after launch, " + (state.listsFromFile.isEmpty ? "from a read" : "from the file")
    }
}

extension Store {
    /// CLA-399 (log only, a proof line): feeds `halfCovers` from the state: the rest on a half
    /// screen's row, its quiet read's start and end, and the covers picked for it. The line of
    /// a read that answers for a row the selection left, or nil. The loader writes the other line.
    nonisolated static func logHalfCovers(_ action: Action, from before: AppState, to state: AppState, effects: [Effect],
                                          clock: HalfCoverClock) -> String? {
        // The tracked half screens: Artists, Playlists, Albums (not the main menu). On any other
        // screen `artRow` keeps the row it had, but the panel does not show (Codex on #1156).
        func tracked(_ s: AppState) -> Bool { s.isHalf(s.top.screen) && s.top.screen != .main }
        let half = tracked(state)
        if state.artRow != before.artRow || half != tracked(before) {
            clock.rest(half ? state.artRow : nil)  // leaving one ends the watch with no line
        }
        for effect in effects {
            if case .readArtTracks(_, let id) = effect { clock.readStarted(id, waiting: max(state.artReads.count - 1, 0)) }
        }
        var line: String?
        if case .artTracksRead(let token, let id, _) = action, before.artReads[id] == token {
            line = clock.readEnded(id, selected: half ? state.artRow : nil)
        }
        if half, state.mainArt != before.mainArt {
            // Codex on #1156: only the covers the panel waits for before it switches (`MainArt`'s
            // `firstCoverID`, the rule `ArtworkLoader.mainArtEmptyLine` uses too): the large one on
            // the iPhone, whose panel draws it over twice the default size; the default one on the
            // Mac. A lookup of another size (the lock card's, a list's) does not end the watch.
            let small = state.platform != .phone
            clock.picked(Set(state.mainArt.compactMap { OfflineCovers.mainArtID($0, smallStandsIn: small) }), row: state.artRow)
        }
        return line
    }
}

extension Playlist {
    /// CLA-247, CLA-401: a list as the play log names it: the main lists by their row's words,
    /// any other list as "an artist", "an album" or "a playlist". Never its ID: an Apple Music
    /// artist or outside album ID holds a name.
    public static func logName(_ id: String) -> String {
        switch id {
        case libraryID: "Albums"
        case songsID: "Songs"
        case allSongsID: "Songs (All)"
        case likedSongsID: "Liked Songs"
        default: isArtistID(id) ? "an artist" : Album.isID(id) ? "an album" : "a playlist"
        }
    }
}
