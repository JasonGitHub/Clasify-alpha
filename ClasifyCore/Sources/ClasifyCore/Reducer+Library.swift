import Foundation

/// CLA-350: the list and load helpers, `applyLibrary` and `applyRefresh`,
/// moved out of Reducer.swift with no change.
extension ReducerRun {
    /// Ends the top frame's load. A pending shuffle starts when the load worked.
    mutating func finishLoad(_ token: Int, ok: Bool) {
        top.loading = false
        top.error = s.offline || !ok
        if ok { top.failStatus = nil }  // CLA-190 (Codex on #481): a read that worked has no number
        if top.screen == .yourMusic && top.error { firstRunFailed() }
        if top.screen == .coverFlow && !top.error { placeCoverFlow() }
        // CLA-257: the panel that a cover tap opened selects the playing song when it is there.
        if let wait = s.panelSong, top.screen == .albumPanel(album: wait.album) {
            s.panelSong = nil
            if !top.error, let row = s.panelRow(of: wait.song, in: wait.album) {
                top.sel = row
                top.off = max(row - s.shownRows + 1, 0)
            }
        }
        if s.shuffleToken == token && !top.error {
            s.shuffleToken = nil
            // Now Playing takes the loading frame Shuffle Songs opened, as a list start does, so
            // MENU goes back to the main menu. An empty list, or one with only missing songs, stays.
            let list = top.screen.songList ?? top.screen.nowLoadingList ?? s.shuffleTarget  // the list this frame read (CLA-223)
            if s.shuffleTakesFrame && s.tracks(in: list).contains(where: { !$0.missing }) { s.stack.removeLast() }
            shuffle(list)
        }
        // CLA-347: the empty Now Playing whose read failed, or had no song to play, goes back
        // to where Play was pressed, with a built toast. Nothing plays.
        if let msg = leaveNowLoading(&s, token, ok: ok, offline: offlineStart, missing: missingFile) { toast(msg) }
        if s.startToken == token && !top.error {  // CLA-173: a list start waited for this read
            s.startToken = nil
            // Now Playing takes the loading frame's place, so MENU goes back to the row. An
            // empty list stays on screen: there is nothing to play. So does a list with only
            // missing songs (card CR): its gray rows show.
            if s.tracks(in: s.startList).contains(where: { !$0.missing }) { s.stack.removeLast(); startList(s.startList) }
        }
    }
    mutating func loadTrack(_ id: String, autoplay: Bool) {
        s.playGen += 1
        fx.append(.load(trackID: id, context: s.current?.playlist, autoplay: autoplay, generation: s.playGen))
    }
    mutating func seek(_ t: Double) {  // callbacks from before the seek go stale
        if s.resumePick != nil { return }  // CLA-331: not loaded; Play starts it at `s.t`
        if s.oldSongUnloaded { return }  // CLA-323: not loaded either; Play retries the failed pick
        s.failedPick = nil  // a seek (or Prev's restart) acts on the song on screen
        s.playGen += 1
        (s.seekTarget, s.seekAt, s.seekGen, s.seekTrack) = (t, now, s.playGen, s.current?.track)
        fx.append(.seek(t, generation: s.playGen))
    }
    mutating func skip(_ forward: Bool) { s.failedPick = nil; s.audioReportAhead = nil; s.playGen += 1; fx.append(forward ? .next(generation: s.playGen) : .prev(generation: s.playGen)) }  // and from before the skip
    /// `showsNow` false (#1170): a pick on the Duo inner display's song page, which stays open.
    mutating func play(_ pl: String, _ id: String, showsNow: Bool = true) {
        if s.payGated { return payWall(resume: TrackRef(playlist: pl, track: id)) }  // paid flow: a new pick after the free songs
        s.failedPick = nil
        if !s.loadPending { s.beforeLoad = s.current.map { BeforeLoad(current: $0, t: s.t, isPlaying: s.isPlaying) } }
        s.loadPending = true
        markStart()
        if s.current == nil { shiftMainSelection(by: 1) }
        s.audioReportAhead = nil  // CLA-318, Codex on #865: a kept report is for the next song only, not for a pick
        s.current = TrackRef(playlist: pl, track: id)
        s.t = 0; s.isPlaying = true; s.nowMode = .volume
        if showsNow { s.stack.append(Frame(screen: .now)) }
        fx.append(.setShuffle(s.shuffle)); fx.append(.setRepeat(s.repeatMode))
        loadTrack(id, autoplay: true)
    }
    /// CLA-353: a song starts now; on the phone, Play does not pause it until its time moves.
    mutating func markStart() { s.startAskedAt = s.features.playKeepsStart ? now : nil }
    /// Library sync fix B: Play after a failed Apple Music pick loads that pick again, with its
    /// list, on the screen that is open. If it fails again, `beforeLoad` shows the old song again.
    mutating func playFailedPick(_ pick: TrackRef) {
        if s.payGated { return payWall(resume: pick) }
        s.failedPick = nil
        s.beforeLoad = s.current.map { BeforeLoad(current: $0, t: s.t, isPlaying: s.isPlaying) }
        s.loadPending = true
        markStart()
        s.audioReportAhead = nil  // CLA-318: as in `play`
        s.current = pick
        s.t = 0; s.isPlaying = true
        loadTrack(pick.track, autoplay: true)
    }
    /// CLA-331: Play on the last run's song: it loads now, with its list, at its place. The
    /// pay gate comes first, as for any Play.
    mutating func playResumePick(_ pick: TrackRef) {
        if s.payGated { return payWall(resume: pick) }
        s.resumeBox.value.pick = nil
        s.resumeBox.value.started = pick  // a failed load gives it back (`.loadFailed`)
        s.failedPick = nil
        s.beforeLoad = nil
        s.loadPending = true
        markStart()
        s.isPlaying = true
        fx.append(.setShuffle(s.shuffle)); fx.append(.setRepeat(s.repeatMode))
        s.playGen += 1
        // At the place in the load itself: a seek after it would let the song's start sound first.
        fx.append(.loadAt(trackID: pick.track, context: pick.playlist.isEmpty ? nil : pick.playlist,
                          at: s.t > 0 ? s.t : nil, generation: s.playGen))
    }
    /// Reads a list again in the background when its read is older than `staleAfter`.
    /// Only a screen opening, `.activated` and `.libraryStale` call this, so a wheel turn never starts a read.
    mutating func refreshIfStale(_ screen: Screen, after limit: Double = staleAfter) {
        if screen == .artists {
            // Library sync fix D: an old copy of the artists reads again (it was once a session,
            // card BN). On This Mac's artists follow its main-menu reread.
            let key = AppState.artistsKey
            guard s.service != .local, s.artistsLoaded, !s.offline, now - (s.readAt[key] ?? 0) >= limit, !s.refreshing.contains(key) else { return }
            s.refreshing.insert(key)
            return fx.append(.refreshArtists)
        }
        let key = s.readKey(screen)
        let old = now - (s.readAt[key] ?? 0) >= limit
        guard !s.offline, old, !s.refreshing.contains(key) else { return }
        s.refreshing.insert(key)
        fx.append(key.isEmpty ? .refreshPlaylists : .refreshTracks(playlist: key))
    }
    /// CLA-274 (Codex on #794): a read that ran when the library changed ended. Its answer is
    /// shown, but it does not count as fresh: the list reads again now when it is on screen,
    /// else when it opens.
    @discardableResult mutating func readAgainIfOld(_ key: String) -> Bool {
        guard s.staleReads.remove(key) != nil else { return false }
        s.readAt[key] = nil
        refreshShown()
        return true
    }
    /// Reads the song list on screen and the playlist list again, when they were read before.
    mutating func refreshShown() {
        guard s.signedIn else { return }
        let songs = !s.readKey(top.screen).isEmpty  // a song list or Albums
        if songs, s.isLoaded(top.screen) { refreshIfStale(top.screen, after: activationStaleAfter) }
        if s.playlistsLoaded { refreshIfStale(.playlists, after: activationStaleAfter) }
    }
    /// After new rows came in, each frame on `screen` keeps its selected row by ID. A row that
    /// left keeps the index, clamped. The scroll offset moves with the selection, inside the rows
    /// that `screen` shows, which can be under another screen.
    mutating func keepSelection(on screen: Screen, old: [Row]) {
        for f in s.stack.indices where s.stack[f].screen == screen {
            let new = s.rows(for: s.stack[f])
            var frame = s.stack[f]
            let sel = Self.place(of: frame.sel, in: old, now: new) ?? clamp(frame.sel, 0, max(new.count - 1, 0))
            frame.off = clamp(frame.off + sel - frame.sel, max(0, sel - s.shownRows(on: screen) + 1), sel)
            frame.sel = sel
            s.stack[f] = frame
        }
    }
    /// The place in `new` of row `sel` of `old`. A playlist can hold a song more than once: its
    /// second copy stays the second copy, or the last one there is. Nil: the row left.
    @inline(never) private static func place(of sel: Int, in old: [Row], now new: [Row]) -> Int? {
        guard old.indices.contains(sel) else { return nil }
        let row = old[sel]
        var copies = 0, place: Int?
        for i in 0..<sel where old[i] == row { copies += 1 }
        for i in new.indices where new[i] == row {
            place = i
            if copies == 0 { break }
            copies -= 1
        }
        return place
    }
    /// CLA-406: the open artist's albums (`Screen.artistAlbums`) and its rows before a read, nil
    /// when none is open. The screen opens from Artists only, so at most one is in the stack.
    @inline(never) func openArtistAlbums() -> (screen: Screen, rows: [Row])? {
        guard let frame = s.stack.first(where: { $0.screen.artistOfAlbums != nil }) else { return nil }
        return (frame.screen, s.rows(for: frame))
    }
    /// CLA-406: after that read, the selected row stays by its ID, as on Albums.
    @inline(never) mutating func keepArtistAlbums(_ old: (screen: Screen, rows: [Row])?) {
        if let old { keepSelection(on: old.screen, old: old.rows) }
    }
    mutating func keepExtra(_ track: Track) {
        s.extraTracks.removeAll { $0.id == track.id }
        s.extraTracks.append(track)
        if s.extraTracks.count > extraTrackLimit { s.extraTracks.removeFirst(s.extraTracks.count - extraTrackLimit) }
    }
    /// Puts the playlist list in, and keeps the lists that are not playlists (Liked Songs, the
    /// library, Songs, artists, albums) and the tracks already read for playlists still there.
    mutating func setPlaylists(_ playlists: [Playlist]) {
        let read = Dictionary(s.library.map { ($0.id, $0.tracks) }, uniquingKeysWith: { a, _ in a })
        let hidden = s.library.filter { Playlist.isHidden($0.id) && !Album.isID($0.id) }
        let albums = s.library.filter { Album.isID($0.id) }
        let kept = Set(playlists.map(\.id) + hidden.map(\.id) + albums.map(\.id)).union([Playlist.likedSongsID, Playlist.libraryID])
        // The playing playlist is gone: keep the playing track's details for Now Playing.
        if let ref = s.current, !Album.isID(ref.playlist), !kept.contains(ref.playlist), let track = s.track(ref) { keepExtra(track) }
        s.loadedTracks = s.loadedTracks.intersection(kept)
        s.library = hidden + playlists.map {
            var p = $0
            if s.loadedTracks.contains(p.id) { p.tracks = read[p.id] ?? [] }
            return p
        } + albums
        s.playlistsLoaded = true
        s.readAt[AppState.readKey(.playlists)] = now
    }
    /// A current track from outside our copy of the list, such as Spotify's autoplay: read its
    /// details once. A read in flight or a failed read is not started again.
    mutating func readIfUnknown(_ id: String) {
        // CLA-223: an Apple Music song too: the queue of the merged Songs list can hold a song
        // that the list on screen lacks (a playlist read that failed there).
        let song = id.hasPrefix("spotify:track:") || id.hasPrefix("applemusic:song:")
        guard let ref = s.current, s.track(ref) == nil, song, !s.trackReads.contains(id) else { return }
        s.trackReads.insert(id); s.readsPending[id] = now
        fx.append(.readTrack(id))
    }
    /// The Now Playing row comes onto the main menu (`by` 1) or leaves it (-1). Each main menu
    /// frame keeps the row it had selected, so MENU comes back to the row the user picked.
    mutating func shiftMainSelection(by d: Int) {
        for f in s.stack.indices where s.stack[f].screen == .main {
            s.stack[f].sel = max(0, s.stack[f].sel + d)
        }
    }
    mutating func stop() {
        if s.current != nil { fx.append(.stop) }
        s.isPlaying = false; s.current = nil; s.t = 0; s.beforeLoad = nil; s.loadPending = false; s.failedPick = nil; s.startAskedAt = nil
        s.failStopped = false  // CLA-323
        s.resumeBox.value.pick = nil  // CLA-331
    }
    /// The first library read ended setup. Card AY, change 140: "You’re all set" for a beat,
    /// then the main menu.
    mutating func endFirstRead() {
        s.setupDone = true
        if firstRunReady() { return }  // the iPhone's first run holds and fades on its own times
        s.beatUntil = now + AppState.allSetTime(songs: s.firstReadSongs)
    }
    /// Liked Songs is read and "Getting your music" waited for the playlist names (change 191,
    /// CLA-74): the read worked, also if offline since.
    mutating func endHeldRead() {
        s.namesHold = 0
        guard top.screen == .yourMusic && top.loading else { return }
        top.loading = false; top.error = false; top.failStatus = nil  // CLA-190: the read worked
        endFirstRead()
    }
    /// Change 191: holds "Getting your music" until the last playlist name has shown. False
    /// when every name has shown already, or there are none.
    mutating func holdForNames() -> Bool {
        let n = s.firstReadNames.count
        let shown = s.namesAt + AppState.namesEnd(names: n, songs: s.firstReadSongs, late: s.namesLate)
        guard n > 0 && now < shown else { return false }
        s.namesHold = shown
        return true
    }
    @inline(never) mutating func applyLibrary() {
        // CLA-223: a real change of the library (a sync that adds or removes a playlist or a
        // song) makes the merged Songs list old. It stays read (its rows stay on screen) and
        // becomes stale, so the usual refresh reads it again (`Library.reread`, which reads Songs
        // and each playlist again): at once when it shows, else when Songs opens. A first read
        // of another list (`tracksLoaded`, `artTracksRead`: covers, Artists, opening a playlist)
        // brings no change, and a refresh only when its songs changed.
        // `-.infinity`: stale at any time, also soon after launch.
        switch action {
        case .playlistsLoaded where s.loadedTracks.contains(Playlist.allSongsID):
            s.readAt[Playlist.allSongsID] = -.infinity
        case .playlistsRefreshed(let lists?) where s.loadedTracks.contains(Playlist.allSongsID):
            // Repeat work (build 138: 5 playlist rereads in 16 s, all the same): the same
            // playlists (IDs, names, order) are no change. A playlist's songs that changed come
            // with its own reread (`tracksRefreshed` below) or a library change (`libraryStale`).
            // #1463: nor is the first list of a launch, which read together with the All list: that
            // one has its songs already.
            if !s.readAheadBox.value.listWithAll, s.playlistListChanged(lists) { s.readAt[Playlist.allSongsID] = -.infinity }
        case .tracksRefreshed(let id, let tracks) where s.loadedTracks.contains(Playlist.allSongsID):
            if id != Playlist.allSongsID, let tracks, s.keepingKnownCovers(tracks, in: id) != s.allTracks(in: id) {
                s.readAt[Playlist.allSongsID] = -.infinity  // CLA-367: kept cover IDs are no change
            }
        default: break  // `.libraryStale` makes every list stale
        }
        if top.screen == .tracks(playlist: Playlist.allSongsID), s.signedIn, s.isLoaded(top.screen) {
            refreshIfStale(top.screen)  // the merged list on screen reads again now
        }
        switch action {
        case .readFailed(let token, let status):
            guard top.loading, top.token == token else { return }  // stale read
            top.failStatus = status.map { Int32(clamping: $0) }
        case .libraryCounted(let count):
            s.libraryCount = count  // `app_speed` takes it (BetaEvent.swift)
        case .artistsLoaded(let token, let artists):
            guard top.loading, top.token == token else { return }  // stale load
            if let artists {
                s.artists = Playlist.byName(artists, \.name)
                s.artistsLoaded = true
                s.readAt[AppState.artistsKey] = now
            }
            finishLoad(token, ok: artists != nil)

        case .artistsRefreshed(let artists):
            guard s.refreshing.remove(AppState.artistsKey) != nil else { return }
            defer { readAgainIfOld(AppState.artistsKey) }
            guard let artists else { return }
            let old = s.rows(for: Frame(screen: .artists)), oldArtistAlbums = openArtistAlbums()
            s.artists = Playlist.byName(artists, \.name)
            s.artistsLoaded = true  // CLA-183: Search's quiet read can be the first one
            s.readAt[AppState.artistsKey] = now
            keepSelection(on: .artists, old: old)
            keepArtistAlbums(oldArtistAlbums)

        case .playlistsLoaded(let token, let playlists):
            guard top.loading, top.token == token else { return }  // stale load
            defer { readAgainIfOld(AppState.readKey(.playlists)) }  // CLA-367
            if let playlists { setPlaylists(playlists); keepCoverFlow() }
            finishLoad(token, ok: playlists != nil)

        case .playlistsRefreshed(let playlists):
            // Not asked for in this session, for example from before a sign-out.
            guard s.refreshing.remove(AppState.readKey(.playlists)) != nil else { return }
            s.readAheadBox.value.listWithAll = false
            defer { readAgainIfOld(AppState.readKey(.playlists)) }
            // CLA-74: Liked Songs was read first, and "Getting your music" waits for the list.
            let waiting = s.namesHold == .infinity
            guard let playlists else {
                firstRunPlaylists(failed: true)  // covers flow: a failed part counts as ended
                if waiting { endHeldRead() }  // no names to show: setup goes on
                endCoverFlowHold()  // CLA-247: a failed read: Cover Flow opens with the albums
                return
            }
            let old = s.rows(for: Frame(screen: .playlists))
            let again = s.playlistsLoaded
            setPlaylists(playlists)
            firstRunPlaylists(again: again)  // covers flow: the "playlists with covers" part
            keepSelection(on: .playlists, old: old)
            keepCoverFlow()
            endCoverFlowHold()  // CLA-247: the playlists are in
            if top.screen == .yourMusic && top.loading { s.namesAt = now }  // the names fill in from now
            if waiting && !holdForNames() { endHeldRead() }  // no playlists: setup goes on

        case .activated:
            // Card BM, change 258: back from System Settings, Access is off checks again. With
            // access, setup goes on as after Allow; still none, the screen stays as it is.
            if top.screen == .accessOff && !s.restoring {
                s.authAttempt += 1; s.restoring = true
                fx.append(.restoreSession(token: s.authAttempt))
                return
            }
            refreshShown()

        case .libraryStale:
            s.readAt = [:]
            s.staleReads = s.refreshing  // CLA-274: their answers can be from before the change
            // CLA-367 (Codex on #982): and the first reads that run now (a list that opens, a
            // read for the covers). The network came back during them: they may lack covers.
            for f in s.stack where f.loading {
                let key = s.readKey(f.screen)
                if !key.isEmpty || f.screen == .playlists { s.staleReads.insert(key) }
            }
            s.staleReads.formUnion(s.artReads.keys)
            refreshShown()
            // Codex on #982: Albums and Cover Flow also show the All list's albums (CLA-250),
            // which is not their own list, so `refreshShown` does not read it.
            if top.screen == .albums || top.screen == .coverFlow || top.screen.artistOfAlbums != nil { readAllForAlbums() }

        case .coversRemembered(let covers):
            s.rememberedArt = Array(covers.filter(\.allowed).prefix(mainArtCount))
            if s.mainArt.isEmpty { s.mainArt = s.rememberedArt.map(\.track) }

        case .coverIDsRemembered(let table):
            s.rememberedCoverIDs = RememberedCoverIDs(table)
            s.fillRememberedCovers()

        case .coversFound(let landing):
            let whole = s.wholeList(landing)
            if s.land(landing, at: now), landing.list == s.albumsList { firstRunSongCovers(s.allTracks(in: landing.list)) }
            guard let whole else { return }
            takeReread(landing.list, whole, landed: true)
            // The first run and Cover Flow's open wait for the All list with its covers, as before.
            guard landing.list == Playlist.allSongsID else { return }
            firstRunAllAnswered(whole)
            firstRunSongCovers(whole, all: true)
            endCoverFlowHold()

        case .tracksRefreshed, .artTracksRead: applyRefresh()

        case .tracksLoaded(let token, let id, let tracks): tracksLoaded(token, id, tracks)
        default: break
        }
    }

    /// `.tracksLoaded`: a list's first read ended.
    /// Out of `applyLibrary`, with its own debug stack frame.
    @inline(never) private mutating func tracksLoaded(_ token: Int, _ id: String, _ tracks: [Track]?) {
        // CLA-173: read behind the covers, while they still show.
        let onCovers = s.startOnCovers && s.startToken == token && top.screen == .coverFlow
        // CLA-257: the panel that a cover tap opened, read while Now Playing is still over it.
        let n = s.stack.count
        let underNow = s.panelSong != nil && n >= 2 && top.screen == .now && s.stack[n - 2].loading && s.stack[n - 2].token == token
        // Covers flow: the first read, after the flow faded to the main menu at its cap.
        let late = s.firstRunBox.value.lateRead == token && !(top.loading && top.token == token)
        // #1170: the read of the Duo inner display's albums, with no frame of its own.
        let inner = s.inner.load?.token == token && !(top.loading && top.token == token)
        // A read that the offline limit cut (`failed`) still takes its late answer (CTO Q8).
        let innerSongs = s.inner.songs?.token == token && !(top.loading && top.token == token)
        // #1259 way B: the early read of an album that rested in the middle, kept also when
        // the strip moved on, so it is never read for nothing.
        let innerEarly = s.inner.early?.token == token && !(top.loading && top.token == token)
        // CLA-398: the albums read of a Cover Flow open that another screen (Now Playing) opened over.
        let onTop = top.loading && top.token == token
        let flowUnder = onTop ? nil : s.stack.dropLast().lastIndex { $0.screen == .coverFlow && $0.loading && $0.token == token }
        // #1264 point 5: a retry read that MENU left: its songs are kept, no screen changes.
        let left = s.firstRunBox.value.leftRetries.remove(token) != nil
        guard onCovers || underNow || late || inner || innerSongs || innerEarly || flowUnder != nil || onTop || left else { return }  // stale load
        defer { readAgainIfOld(id) }  // CLA-367: it ran when the network came back
        if let read = tracks {
            let tracks = s.keepingKnownCovers(read, in: id)  // CLA-367: a read with no network keeps the covers
            if let i = s.library.firstIndex(where: { $0.id == id }) {
                s.library[i].tracks = tracks; s.library[i].trackCount = tracks.count
            } else if id == Playlist.likedSongsID {
                s.library.insert(Playlist(id: id, name: s.likedSongsName, tracks: tracks), at: 0)
            } else {
                s.library.append(Playlist(id: id, name: "", tracks: tracks))
            }
            s.loadedTracks.insert(id)
            s.readAt[id] = now
        }
        if innerEarly {
            s.inner.early = nil
            // Codex on 7358760: an early read that no open took has no screen: it ends nothing else.
            if !innerSongs { return }
        }
        if left { return }
        if late { return firstRunLateRead(ok: tracks != nil) }
        if s.firstRunBox.value.retryRead == token && top.token == token { return firstRunRetryAnswered(ok: tracks != nil) }
        if inner { return innerReadAnswered(ok: tracks != nil) }
        if innerSongs { return innerSongsAnswered(ok: tracks != nil) }
        if underNow {
            s.stack[n - 2].loading = false
            s.stack[n - 2].error = s.offline || tracks == nil
            if let wait = s.panelSong, !s.stack[n - 2].error, let row = s.panelRow(of: wait.song, in: wait.album) {
                s.stack[n - 2].sel = row
                s.stack[n - 2].off = max(row - panelRows + 1, 0)
            }
            s.panelSong = nil
            if s.coverTap != nil { s.coverTap?.stack = s.stack }  // a read is no change of the person's: the fly goes on
            return
        }
        if let i = flowUnder {
            if tracks != nil, s.coverFlowHoldAt != nil { return }  // the hold's end opens it
            s.stack[i].loading = false
            s.stack[i].error = s.offline || tracks == nil
            if !s.stack[i].error { placeCoverFlow(at: i) }
            return
        }
        // CLA-247: the albums are in, and Cover Flow still waits for the playlist list.
        if tracks != nil, !onCovers, s.coverFlowHoldAt != nil, top.screen == .coverFlow, top.token == token { return }
        if onCovers {
            s.startOnCovers = false; s.startToken = nil
            if tracks == nil || s.offline { return toast("Can’t reach \(s.words.service)") }
            return startList(id)  // an empty album plays nothing: the covers stay
        }
        if top.screen == .yourMusic, let tracks, !s.offline {
            // Card AY, change 191: "Getting your music" stays until every name has shown.
            // CLA-74: when the read at login ended before the playlist list came, it also
            // waits for the list. The bar and the counts end full, also if the last reports
            // come late; the count also sets the pace (changes 266 and 267).
            s.readDone = tracks.count; s.readTotal = tracks.count
            s.readAlbums = Set(tracks.compactMap { $0.album?.id }).count
            if s.firstReadSongs == nil { s.firstReadSongs = tracks.count; s.firstReadSongsAt = now }
            firstRunSongCovers(tracks)
            // The iPhone's first run shows no names list, so it does not wait for it (CTO, case 11).
            let names = !firstRunRunsNow()
            let listPending = names && s.namesAt == 0 && s.refreshing.contains(AppState.readKey(.playlists))
            if listPending { s.namesHold = .infinity }
            if listPending || (names && s.namesAt > 0 && holdForNames()) { return }
        }
        finishLoad(token, ok: tracks != nil)
        if top.screen == .yourMusic && !top.error { endFirstRead() }
    }
    /// A list read again and a list read for the covers, out of `applyLibrary`: one function
    /// for all of them came near the 512 KB of a macOS test thread (CLA-187, CLA-306).
    @inline(never) mutating func applyRefresh() {
        switch action {
        case .tracksRefreshed(let id, let tracks):
            guard s.refreshing.remove(id) != nil else { return }
            // CLA-367 (Codex on #982): All is not the list on screen; it reads again by itself.
            defer { if readAgainIfOld(id), id == Playlist.allSongsID { readAllForAlbums() } }
            guard let tracks else { return }
            takeReread(id, tracks)

        case .artTracksRead(let token, let id, let answer):
            guard s.artReads[id] == token else { return }  // a read from before a logout or reset
            s.artReads[id] = nil
            if id == Playlist.allSongsID, answer == nil || !s.coverReads.held.contains(id) { firstRunAllAnswered(answer) }  // log only
            // CLA-335: Cover Flow waited for the All list: it shows its covers now (also on a failed read).
            // CLA-367: it ran when the network came back (runs last). The All list for Albums and
            // Cover Flow (CLA-250) is not the list on screen, so `refreshShown` does not read it.
            defer { if readAgainIfOld(id), id == Playlist.allSongsID { readAllForAlbums() } }
            defer { if id == Playlist.allSongsID { endCoverFlowHold() } }
            // CLA-348: the restored song's list. It goes in as any quiet read's list, with three
            // changes: an empty answer keeps nothing, the song on screen keeps its own copy, and
            // an album's list is kept hidden, as an opened album keeps it.
            let mine = s.resumeBox.value.listToken == token && s.resumeBox.value.list == id
            var kept = answer
            if mine {
                s.resumeBox.value.listToken = nil
                guard let read = answer else { s.resumeBox.value.listFailed = true; return }  // tried again later
                s.resumeBox.value.list = nil  // answered: not read again
                guard !read.isEmpty else { return }
                if let ref = s.current, ref.playlist == id, let shown = s.extraTracks.last(where: { $0.id == ref.track }),
                    let i = read.firstIndex(where: { $0.id == ref.track }) { kept?[i] = shown }
            }
            guard let read = kept, !s.loadedTracks.contains(id) else { return }
            if id == Playlist.allSongsID, !s.coverReads.held.contains(id) { firstRunSongCovers(read, all: true) }  // the All read at Allow: after the first read's
            let tracks = s.keepingKnownCovers(read, in: id)  // CLA-367: a read with no network keeps the covers
            let albumsFrom = (id == Playlist.allSongsID || id == Playlist.likedSongsID) && s.albumsHaveAll  // #1340
            let oldAlbums = albumsFrom ? s.rows(for: Frame(screen: .albums)) : nil  // CLA-250
            let oldArtists = oldAlbums == nil ? nil : s.rows(for: Frame(screen: .artists))  // step E
            let oldArtistAlbums = openArtistAlbums()  // CLA-406
            // Kept like an open's read, so opening the playlist later needs no read.
            if let i = s.library.firstIndex(where: { $0.id == id }) {
                s.library[i].tracks = tracks; s.library[i].trackCount = tracks.count
            } else if id == Playlist.likedSongsID {  // first, as an open's read puts it; not a Playlists row
                s.library.insert(Playlist(id: id, name: s.likedSongsName, tracks: tracks), at: 0)
            } else if id == Playlist.libraryID || id == Playlist.songsID || id == Playlist.allSongsID || Playlist.isArtistID(id) {
                // The main menu's covers on Apple Music, the read-ahead of Songs, or an artist's covers on
                // Artists (CLA-222), kept as an open's read keeps them; not a Playlists row.
                s.library.append(Playlist(id: id, name: "", tracks: tracks))
            } else if mine && Album.isID(id) {  // CLA-348: hidden, kept once by `setPlaylists`
                s.library.append(Playlist(id: id, name: "", tracks: tracks))
            } else {
                return  // the playlist is gone
            }
            s.loadedTracks.insert(id)
            s.readAt[id] = now
            if let oldAlbums { keepAlbums(old: oldAlbums) }
            if let oldArtists { keepSelection(on: .artists, old: oldArtists) }
            keepArtistAlbums(oldArtistAlbums)
        default: break
        }
    }

    /// A list read again goes in over its rows: each screen keeps its selection. `landed` (#1425): the
    /// same read, now with every cover (`CoverLanding.tracks`), so it is no newer read.
    @inline(never) mutating func takeReread(_ id: String, _ read: [Track], landed: Bool = false) {
        guard let i = s.library.firstIndex(where: { $0.id == id }) else { return }
        let tracks = s.keepingKnownCovers(read, in: id)  // CLA-367: a read with no network keeps the covers
        // The screens that show this list: the song list, and for Liked Songs, Albums and its albums.
        var screens = [Screen.tracks(playlist: id)]
        // The library's albums: each read album is its songs there, so it changes with them.
        // CLA-250: with the Library setting All, the All list holds the songs of the albums
        // that only playlist songs have, so they change with it.
        // #1340: Favorite Songs gives them the songs that only it has, so it changes them too.
        let withAll = (id == Playlist.allSongsID || id == Playlist.likedSongsID) && s.albumsHaveAll
        let albums = id == Playlist.libraryID || withAll ? s.library.map(\.id).filter(Album.isID) : []
        // CLA-250 step E: and the songs of the opened artists that only playlist songs have.
        let artists = withAll ? s.library.map(\.id).filter { Playlist.outsideArtistName($0) != nil } : []
        for f in s.stack where (s.readKey(f.screen) == id || albums.contains(s.readKey(f.screen)) || artists.contains(s.readKey(f.screen)))
            && !screens.contains(f.screen) {
            screens.append(f.screen)
        }
        let old = screens.map { s.rows(for: Frame(screen: $0)) }
        // CLA-250: the All list's albums show in Albums and Cover Flow too.
        let oldAlbums = withAll && !screens.contains(.albums)
            ? s.rows(for: Frame(screen: .albums)) : nil
        let oldArtists = withAll ? s.rows(for: Frame(screen: .artists)) : nil  // step E: and in Artists
        // CLA-406: and in an artist's albums. A library reread has that screen in `screens`.
        let oldArtistAlbums = withAll ? openArtistAlbums() : nil
        // The playing track left the list (or its album): keep its details for Now Playing.
        // An album that was not read shows its liked songs, so it changes with Liked Songs.
        let pl = s.current?.playlist ?? ""
        let shows = pl == id || albums.contains(pl) || artists.contains(pl)  // step E: an opened outside artist (Codex on #763)
            || (id == s.albumsList && Album.isID(pl) && !s.loadedTracks.contains(pl))
        let playing = shows ? s.current.flatMap { s.track($0) } : nil
        if landed { s.coverReadsBox.value.held.remove(id) }  // #1425: its albums join now
        s.library[i].tracks = tracks; s.library[i].trackCount = tracks.count
        for j in s.library.indices where albums.contains(s.library[j].id) {
            // CLA-250 (Codex on #756): from the library or the All list, as `tracks(in:)` gives
            // them, so a library reread never empties an album that only playlists have.
            let album = s.library[j].id
            // CLA-250 step D: an album from outside the library that is still there keeps its
            // own read, the whole album from the catalog; one that left has no songs, and gets
            // its playlist songs again when it comes back (Codex on #757).
            if Album.songs(album, in: s.allTracks(in: s.albumsList)).isEmpty && !s.library[j].tracks.isEmpty
                && !s.albumSongs(album).isEmpty { continue }
            s.library[j].tracks = s.albumSongs(album); s.library[j].trackCount = s.library[j].tracks.count
            // Codex on #757: an outside album that left is read again at its next open, so
            // its screen gets the same songs as the queue (the kept catalog read).
            if s.library[j].tracks.isEmpty && Album.songs(album, in: s.allTracks(in: s.albumsList)).isEmpty {
                s.loadedTracks.remove(album); s.readAt[album] = nil
            }
        }
        // Step E: an opened artist from outside the library has the All list's songs, as the
        // player queues them; one that left has none and is read again at its next open.
        for j in s.library.indices where artists.contains(s.library[j].id) {
            let artist = s.library[j].id
            s.library[j].tracks = s.outsideArtistSongs(artist); s.library[j].trackCount = s.library[j].tracks.count
            if s.library[j].tracks.isEmpty { s.loadedTracks.remove(artist); s.readAt[artist] = nil }
        }
        if let ref = s.current, let playing, s.track(ref) == nil { keepExtra(playing) }
        if !landed { s.readAt[id] = now }
        for (screen, rows) in zip(screens, old) { keepSelection(on: screen, old: rows) }
        if let oldAlbums { keepAlbums(old: oldAlbums) }  // CLA-250
        if let oldArtists { keepSelection(on: .artists, old: oldArtists) }
        keepArtistAlbums(oldArtistAlbums)
        // Cover Flow opens again on the album it shows now, also when its album left.
        if let flow = s.stack.last(where: { $0.screen == .coverFlow }) {
            let albums = s.coverFlowAlbums
            if albums.indices.contains(flow.sel) { s.coverFlowAlbum = albums[flow.sel].id }
        }
    }
}
