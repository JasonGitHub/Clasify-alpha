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
        case .loadFailed(let message, let gen): log.add("load failed gen \(gen): \(message)")
        case .playbackFailed(let message, let gen): log.add("play failed gen \(gen): \(message)")
        case .readFailed(let token, let status): log.add("read failed token \(token) status \(status.map(String.init) ?? "-")")
        case .tick where state.top.screen == .now && before.top.screen != .now && state.stack.count == before.stack.count + 1:
            log.add("idle: Now Playing from \(before.top.screen.eventName)")
        case .resumeRead(_, let id, let tracks) where before.resumeBox.value.reading:  // CLA-331, no IDs
            let found = tracks?.contains { $0.id == id } ?? false
            log.add("resume spot: " + (state.resumePick != nil ? "found" : tracks == nil ? "read failed"
                : found ? "another song showed first" : "song gone"))
        case .accountChanged:  // CLA-269: the decision the reducer took
            log.add("account changed: " + (state.restoring && !before.restoring ? "lists and queue forgotten, reading again" : "nothing done"))
        default: break
        }
        for effect in effects {
            switch effect {
            case .load(let id, let context, let autoplay, let gen):
                // The row picked on the screen before the action: a select opens Now Playing first.
                log.add("send load track \(id) list \(context ?? "-") row \(before.top.sel) on \(before.top.screen) autoplay \(autoplay) gen \(gen)")
            case .loadAt(let id, let context, let at, let gen):  // CLA-331
                log.add("send load track \(id) list \(context ?? "-") at \(at.map { "\(Int($0)) s" } ?? "0") autoplay true gen \(gen)")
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
        if !state.toast.isEmpty && state.toast != before.toast { log.add("toast \(state.toast)") }
        if state.settings.playValues != before.settings.playValues { log.add(state.settings.playValues) }
        for line in artLog.lines(from: before, to: state, now: now) { log.add(line) }  // CLA-334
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
            log.add("cover flow open waits for the playlist list")
        } else if state.top.screen == .coverFlow && before.top.screen != .coverFlow {
            let list = state.playlistsLoaded ? "read" : state.refreshing.contains(AppState.readKey(.playlists)) ? "reading" : "not read"
            log.add("cover flow open: playlists \(list)")
        }
        if before.coverFlowHoldAt != nil && state.coverFlowHoldAt == nil {
            let why = state.playlistsLoaded && !before.playlistsLoaded ? "playlists in" : action == .tick ? "time limit" : "read failed or left"
            log.add("cover flow wait ended: \(why)")
        }
    }

    /// A list's name for the play log: the main lists by name, any other by its kind only.
    static func listName(_ id: String) -> String {
        switch id {
        case Playlist.libraryID: "Albums"
        case Playlist.songsID: "Songs"
        case Playlist.allSongsID: "Songs (All)"
        case Playlist.likedSongsID: "Liked Songs"
        default: Playlist.isArtistID(id) ? "an artist" : Album.isID(id) ? "an album" : "a playlist"
        }
    }
}

extension Settings {
    /// CLA-230: the settings that change what plays, as one log line.
    public var playValues: String {
        "settings library \(songsScope.rawValue), cover flow \(coverFlowShows.rawValue), "
            + "shuffle \(shuffle), repeat \(repeatMode.rawValue)"
    }
}
