import Foundation

/// CLA-350: `applyPlayback`, `applyButtons` and the start list and Cover Flow helpers,
/// moved out of Reducer.swift with no change.
extension ReducerRun {
    /// Plays the list in shuffle, from a random song.
    mutating func shuffle(_ list: String) {
        let songs = s.tracks(in: list).filter { !$0.missing }  // card CR: never start on a missing file
        guard !songs.isEmpty else { return }
        s.shuffle = true  // before play, so the engine gets shuffle on with the load
        play(list, songs[env.random(songs.count)].id)
    }
    /// The Shuffle Songs row, and Play with nothing to resume (CLA-61; CLA-161, Jason 12:24 JST
    /// 11-20: Play does what Shuffle Songs does). The whole list shuffles from a random song,
    /// with Shuffle on: Songs on Apple Music, Liked Songs on Spotify. A list not read yet loads first.
    /// CLA-223: with the Songs setting All, the list is `Playlist.allSongsID`, which the `Library`
    /// builds from the songs and every playlist. It loads the same way, in one read.
    mutating func shuffleSongs() {
        if s.offline { return toast(offlineStart) }
        let list = s.shuffleTarget
        // While a list loads, open nothing more, so no frame is left loading under another.
        if top.loading {
            // The shuffle list that loads starts when it is read. A start already pending stays as it is.
            guard top.screen == .tracks(playlist: list), s.shuffleToken != top.token else { return }
            s.shuffleToken = top.token; s.startToken = nil
            s.shuffleTakesFrame = false  // the person opened this list: Now Playing opens over it
            return
        }
        if s.loadedTracks.contains(list) {
            shuffle(list)
        } else {  // not read yet: load, then shuffle
            // CLA-347: on the iPhone, Now Playing opens at once in its empty form while it reads.
            open(s.features.playOpensNow ? .nowLoading(list: list) : .tracks(playlist: list))
            s.shuffleToken = s.tok; s.startToken = nil; s.shuffleTakesFrame = true
        }
    }
    /// CLA-173: Play on a playlist or album row starts it on Now Playing, like the iPod. Now
    /// Playing opens over the row's own screen, so MENU goes back to the same row. A list not
    /// read yet shows its loading look while it reads, as Shuffle Songs does, and Now Playing
    /// then takes its place. An empty list opens. Cover Flow's covers: see `.play`.
    mutating func playList(_ id: String, on screen: Screen) {
        if s.offline { return toast(offlineStart) }
        if s.isLoaded(screen) && s.tracks(in: id).contains(where: { !$0.missing }) {  // card CR: else the gray rows show
            refreshIfStale(screen)  // as opening it would: an old copy reads again behind Now Playing
            return startList(id)
        }
        open(screen)
        if top.loading { s.startToken = top.token; s.startList = id; s.shuffleToken = nil }
    }
    /// Starts a read list as a song pick does: from its first song, or with Shuffle on from a
    /// random song, so the queue is the same as a pick in that list. An empty list plays nothing.
    mutating func startList(_ id: String) {
        let songs = s.tracks(in: id).filter { !$0.missing }  // card CR: never start on a missing file
        guard !songs.isEmpty else { return }
        play(id, songs[s.shuffle ? env.random(songs.count) : 0].id)
    }
    /// CLA-220: a new playlist list moves Cover Flow's covers; Cover Flow stays on the cover it showed.
    mutating func keepCoverFlow() {
        guard let i = s.stack.lastIndex(where: { $0.screen == .coverFlow }) else { return }
        let albums = s.coverFlowAlbums
        if let id = s.coverFlowAlbum, let sel = s.coverFlowIndex(of: id, in: albums) {
            s.stack[i].sel = sel
            s.coverFlowAlbum = albums[sel].id  // CLA-333: an ID that moved
        } else {
            s.stack[i].sel = min(s.stack[i].sel, max(albums.count - 1, 0))
        }
    }
    /// Cover Flow opens on the playing album, else on the album it showed last, else on the
    /// middle album (card AE). `frame`: the Cover Flow frame's place in the stack, the top by
    /// default (CLA-398: a held open can end under Now Playing).
    mutating func placeCoverFlow(at frame: Int? = nil) {
        let i = frame ?? s.stack.count - 1
        let albums = s.coverFlowAlbums
        let playing = s.current.flatMap { s.track($0)?.album?.id }
        func index(_ id: String?) -> Int? {
            guard let id else { return nil }
            return s.coverFlowIndex(of: id, in: albums)
        }
        // CLA-220: a playing playlist that Cover Flow shows comes first, as a playing album does.
        let list = s.current.map(\.playlist).flatMap { Album.isID($0) ? nil : $0 }
        s.stack[i].sel = index(list) ?? index(playing) ?? index(s.coverFlowAlbum) ?? albums.count / 2
        s.stack[i].off = 0
        if albums.indices.contains(s.stack[i].sel) { s.coverFlowAlbum = albums[s.stack[i].sel].id }
    }
    /// Moves Cover Flow by `d` albums, or by `d` letters while the big letter shows. A wheel
    /// step counts toward a fast spin; the ⏮ ⏭ buttons always move one album.
    /// CLA-369: counts one Cover Flow wheel step in direction `sign` for the big letter: the phone
    /// needs one full circle in one go (a turn back counts again). True when the letter shows
    /// after it. CLA-370: the thumb's follow counts its own 24-degree steps here too.
    @discardableResult mutating func countWheelStep(_ sign: Int) -> Bool {
        let thumb = s.features.letterThumb
        if let thumb, s.letterUntil > 0 { s.letterUntil = now + thumb.rest; return true }
        let spin = top.screen == .coverFlow ? s.features.fastSpin : .phoneLists  // only the iPhone's lists count
        if spin.oneWay && s.coverFlowStepSign != sign { s.coverFlowSteps = [] }
        s.coverFlowStepSign = sign
        s.coverFlowSteps = Array((s.coverFlowSteps + [now]).suffix(spin.steps))
        let fast = s.coverFlowSteps.count == spin.steps && now - s.coverFlowSteps[0] <= spin.time
        if fast || s.letterUntil > 0 { s.letterUntil = now + (thumb?.rest ?? letterTime) }
        // #1491: after these letters the next ones need a whole new turn.
        if fast && thumb != nil { s.coverFlowSteps = []; s.letterSteps = 0 }
        return s.letterUntil > 0
    }
    /// #1473: a wheel step on Artists, Albums or Songs. It counts toward `FastSpin.phoneLists`.
    /// While the letter shows, each second step goes to the first item of the next or previous
    /// letter, on the top row (at the list's end: as high as the list allows). False: the step
    /// moves rows, as on every other list, also at the last letter (#1491).
    @inline(never) mutating func moveByLetter(_ d: Int) -> Bool {
        guard d != 0, let list = s.letterList, list.count > 0 else { return false }
        if s.letterUntil > 0 && now > s.letterUntil { s.letterUntil = 0 }  // before its tick
        let jumps = s.letterUntil > 0
        var sel = clamp(top.sel, 0, list.count - 1)
        var scrolls = false
        for _ in 0..<abs(d) {
            if jumps { if let to = letterStep(d.signum(), from: sel, in: list) { sel = to } else { scrolls = true } }
            countWheelStep(d.signum())
        }
        guard jumps, !scrolls || sel != top.sel else { return false }
        if sel != top.sel {
            top.sel = sel
            top.off = min(sel, max(list.count - s.shownRows, 0))
        }
        s.scrollUntil = now + scrollBarTime
        return true
    }
    /// #1473: another screen came, so the lists' letter and its count end, also for MENU back.
    @inline(never) mutating func letterAfter(_ was: Screen) {
        guard s.features.letterLists, was != top.screen else { return }
        switch was {
        case .artists, .albums, .tracks: s.letterUntil = 0; s.coverFlowSteps = []
        default: break
        }
    }
    mutating func moveCoverFlow(_ d: Int, wheel: Bool) {
        guard !top.loading, !top.error, d != 0 else { return }
        let albums = s.coverFlowAlbums
        guard !albums.isEmpty else { return }
        var sel = clamp(top.sel, 0, albums.count - 1)
        if s.lettersFollowThumb && now > s.letterUntil { s.letterUntil = 0 }  // before its tick
        for _ in 0..<abs(d) {
            if wheel && s.letterUntil > 0, let to = letterStep(d.signum(), from: sel, in: LetterList(albums)) {
                sel = to
            } else {
                sel = clamp(sel + d.signum(), 0, albums.count - 1)
            }
            if wheel { countWheelStep(d.signum()) }
        }
        top.sel = sel
        s.coverFlowAlbum = albums[sel].id
    }
    @inline(never) mutating func applyButtons() {
        /// Play/pause of the song that plays (Now Playing's ⏯, and the lock card's).
        func playPause() {
            if !s.isPlaying && s.offline { return toast("You’re offline right now") }
            if !s.isPlaying, let pick = s.resumePick { return playResumePick(pick) }  // CLA-331
            if !s.isPlaying, let pick = s.failedPick { return playFailedPick(pick) }
            // CLA-353: a song that is starting goes on; the press does nothing (its tap stays).
            if s.isPlaying, let asked = s.startAskedAt, now - asked < startHold { return }
            s.startAskedAt = nil
            s.failedPick = nil  // Pause: the user stays with the song on screen
            s.isPlaying.toggle()
            fx.append(s.isPlaying ? .resume : .pause)
        }
        /// ⏭ or ⏮ on the song that plays.
        func skipKey(_ forward: Bool) {
            guard s.current != nil else { return }
            // CLA-331: the last run's song is not loaded: ⏮ goes back to its start, ⏭ does nothing,
            // and neither starts it. Play does.
            if s.resumePick != nil { if !forward { s.t = 0 }; return }
            if s.oldSongUnloaded { return }  // CLA-323: no queue to skip in; Play retries the failed pick
            // Paid flow: the stopped song plays again after the unlock (⏮ too, as a Repeat One loop).
            if s.payGated { return payWall(resume: s.current) }
            if forward {
                if s.offline { return toast(offlineStart) }  // a skip offline would leave UI and player on different tracks
                skip(true)  // `current` follows when the engine reports `.trackChanged`
            } else if s.t > 3 { s.t = 0; seek(0) } else if s.offline { toast(offlineStart) } else { skip(false) }
        }
        switch action {
        case .menu:
            if top.screen == .now && s.nowMode != .volume { s.nowMode = .volume; s.overlayUntil = 0; return }
            // Not in the mockup: a closed browser tab would leave the login waiting forever.
            if top.screen == .auth { s.stack.removeLast(); fx.append(.cancelLogIn); return }
            if top.screen == .spotifyApp || top.screen == .accessOff { return }  // cards BB, BM: MENU does nothing
            if top.screen == .activate {  // card BW: like "Cancel" on 320 and 321, else nothing
                if s.activateStep == .browserOpen || s.activateStep == .checkMail { cancelActivate() }
                return
            }
            if top.screen == .premium { return leavePremium() }  // card AX: back to the login
            if top.screen == .color && !s.setupDone && s.bodyOn { return openSetupPick(.pickBody) }  // CLA-196
            if (top.screen == .color || top.screen == .pickBody) && !s.setupDone {
                // CLA-62 (Jason, 12:47 JST 11-10): back to Hello, which starts again. A color
                // that was turned to but not pressed is dropped; the saved one stays.
                s.stack = [Frame(screen: .hello)]; s.helloAt = now
                return
            }
            if firstRunRetryBack() { return }  // #1264 point 5: the iPhone's retry wait, back to "Can’t reach"
            if s.stack.count < 2 { return }
            if top.screen == .settings, let service = s.pendingService {
                s.pendingService = nil
                if service != s.service { return switchService(to: service) }  // back on the old value: nothing happens
            }
            if top.screen == .coverFlow { s.letterUntil = 0; s.coverFlowSteps = [] }
            s.stack.removeLast(); s.nowMode = .volume
            // Change 213: back from Licenses (or Activation), the idle clock starts again from the pose it left.
            if top.screen == .about { s.aboutIdleAt = now }
            // Card BA, change 151: the first MENU press back toward the main menu ends the MENU
            // hint for good, also before it shows.
            if s.setupDone && s.stack.first?.screen == .main { s.hintsDone.insert(.menu) }

        case .searchType, .searchDelete: searchKey(&s, action)
        case .toggleShuffle: toggleShuffle()
        case .cycleRepeat: setRepeat(s.repeatMode.next)

        case .play:
            if s.setupDone { s.hintsDone.insert(.playPause) }  // card BA, change 176: any press ends that hint
            // The tour's Play starts Shuffle Songs on Now Playing, also when Spotify already had a
            // song when Clasify started (change 199, CLA-161).
            if s.tour == .tourPlay && top.screen == .main { return shuffleSongs() }
            // CLA-173: a playlist or album row, or Cover Flow's covers, start that list. A list
            // start that waits for its read stays as it is. Every other screen and row: as before.
            // CLA-199: an artist row starts that artist's songs, on Artists as on Search.
            if (top.loading && s.startToken == top.token) || s.startOnCovers { return }
            if top.screen == .coverFlow, !top.loading, s.coverFlowAlbums.indices.contains(top.sel) {
                let id = s.coverFlowAlbums[top.sel].id
                s.letterUntil = 0; s.coverFlowSteps = []  // as Select: MENU comes back with no letter
                // Now Playing opens over the covers. An empty album plays nothing and the covers stay.
                if s.offline { return toast(offlineStart) }
                if s.isLoaded(.albumPanel(album: id)) { refreshIfStale(.albumPanel(album: id)); return startList(id) }
                // Not read yet: the covers stay, with the album in the middle, while it reads.
                s.tok += 1
                s.startToken = s.tok; s.startList = id; s.startOnCovers = true; s.shuffleToken = nil
                return fetch(.albumPanel(album: id))
            }
            // CLA-183, card CS: on Search, Play plays the selected result; with none selected, nothing.
            if top.screen == .search && !s.searchPicked { return }
            if top.screen.isList, !top.loading, case let rows = s.rows(for: top), rows.indices.contains(top.sel) {
                switch rows[top.sel] {
                case .playlist(let id), .album(let id), .artistSongs(let id):  // CLA-406: "All", the artist's songs
                    return playList(id, on: .tracks(playlist: id))
                case .artist(let id):  // CLA-259: its popular songs with the Artists setting Popular
                    let list = s.artistList(id)
                    return playList(list, on: .tracks(playlist: list))
                case .foundSong(let id, let list): return s.offline ? toast(offlineStart) : play(list, id)
                default: break
                }
            }
            guard s.current != nil else {
                // CLA-61, CLA-161: nothing to resume, so Play does what Shuffle Songs does. Only on
                // the main screens: never during setup, at login, or on the Spotify App screen.
                guard s.signedIn, s.stack.first?.screen == .main, top.screen != .spotifyApp else { return }
                // CLA-338: the last run's song is on its way: it plays once found (`.resumeRead`),
                // or Shuffle Songs after `resumePlayWait`.
                if s.resumeWaiting != nil, !s.payGated, !s.offline {
                    // A read that failed runs no more until the network or the front comes back:
                    // Shuffle Songs at once, and the spot goes (CTO on #904).
                    guard !s.resumeBox.value.failed else { s.resumeBox.value.waiting = nil; return shuffleSongs() }
                    if !s.resumeBox.value.playOnRestore { s.resumeBox.value.playOnRestore = true; s.resumeBox.value.playAskedAt = now }
                    return
                }
                return shuffleSongs()
            }
            playPause()

        case .next:
            if s.setupDone { s.hintsDone.insert(.next) }  // card BA, change 177: any press ends that hint
            // The skin's ⏭ button moves Cover Flow (card AE).
            if top.screen == .coverFlow { return moveCoverFlow(1, wheel: false) }
            skipKey(true)

        case .prev:
            if top.screen == .coverFlow { return moveCoverFlow(-1, wheel: false) }
            skipKey(false)

        case .transport(let key):
            // CLA-224: the lock card shows the song that plays, so its keys skip no screen
            // branch (a selected row, Search, Cover Flow): only Now Playing's own work.
            guard s.current != nil else { return }
            switch key {
            case .playPause: playPause()
            case .next: skipKey(true)
            case .prev: skipKey(false)
            }
        default: break
        }
    }
    @inline(never) mutating func applyPlayback() {
        switch action {
        case .tick: tick()

        case .position(let t, let gen):
            // Soon after a seek, a position far from the target is from an earlier seek.
            // With Repeat One, a seek near the end can wrap to the start of the same track.
            let since = now - s.seekAt
            let end = s.current.flatMap { s.track($0)?.duration } ?? .infinity
            let wrapped = s.repeatMode == .one && s.seekTarget >= end - seekSettle && t <= seekSlack + since
            if gen == s.seekGen && s.current?.track == s.seekTrack && since < seekSettle && !wrapped
                && abs(t - s.seekTarget) > seekSlack + since { return }
            guard let ref = s.current, gen == s.playGen else { return }
            let last = s.t
            if t > last { s.startAskedAt = nil }  // CLA-353: the time moved, so the music came
            s.t = t; s.beforeLoad = nil; s.loadPending = false  // the load plays
            // Paid flow: the last free song went back to its start (Repeat One, or a list of one).
            // Not when the person seeks back to the start; a wrap after a seek to the end is a loop.
            let seekBack = since < seekSettle && s.seekTarget < loopSlack
            // A song with no known length (its read failed): a jump back from past the count is a loop.
            let nearEnd = end.isFinite ? last >= end - loopSlack : last >= freeSongSeconds
            if s.payGated && nearEnd && t < loopSlack && !seekBack { return payWall(resume: ref) }
            // Paid flow: a song counts once, after `freeSongSeconds` (a seek counts as play).
            if s.freeCounts && t >= freeSongSeconds && s.freeSongs.count < freeSongLimit && !s.freeSongs.contains(ref.track) {
                s.freeSongs.append(ref.track)
            }

        case .volumeReported(let percent):  // Spotify's volume stays in `volume` / `spotifyVolume`
            guard s.service != .spotify else { return }
            let volume = clamp(percent, 0, 100)
            // The phone's side buttons show the volume bar on Now Playing, as the wheel does. The
            // echo of our own `.setVolume` and the first read at start bring no new value, so they
            // open nothing. An open scrub, shuffle or repeat slider stays, so a turn is not cut.
            if volume != s.volume && s.features.buttonVolumeBar && top.screen == .now
                && s.current != nil && s.nowMode == .volume {
                s.overlayUntil = now + 1.5
            }
            s.volume = volume

        case .trackEnded(let gen):  // the engine already stopped; Repeat One and All never end
            guard s.isPlaying, s.current != nil, gen == s.playGen else { return }
            if s.payGated { return payWall(resume: s.current) }  // paid flow: the last free song ended
            s.isPlaying = false; s.t = 0
            if s.downloadedOnly { toast(offlineStart) }  // CLA-396: the downloaded songs ran out

        case .trackChanged(let id, let playing, let gen):
            // Same playlist. A track that is not in our copy of it still shows as current, by ID.
            guard s.current != nil, gen == s.playGen else { return }
            s.isPlaying = playing; s.beforeLoad = nil; s.loadPending = false; s.failedPick = nil  // the load plays
            s.failStopped = false  // CLA-323: a queue plays again
            if let ref = s.current, ref.track != id, s.payGated { return payWall(resume: TrackRef(playlist: ref.playlist, track: id)) }  // paid flow: another song came
            if s.current?.track != id {
                // CLA-170: an unknown song keeps the last known words (fast Next: still the first one's).
                if let known = s.current.flatMap({ s.track($0) }) { s.heldWords = NowWords(title: known.title, artist: known.artist) }
                s.current?.track = id; s.t = 0
            }
            readIfUnknown(id)

        case .audioBadge(let badge, let id):
            // The phone only. A late report for an earlier song does not change the mark.
            guard s.features.audioBadge else { return }
            // CLA-318: a report before its song is kept for it (`audioReportAhead`).
            if s.current?.track == id { s.audioReport = AudioBadgeReport(badge, track: id) } else { s.audioReportAhead = AudioBadgeReport(badge, track: id) }

        case .libraryAddEnded(let result, let id):
            let shown = s.addsRunning.removeValue(forKey: id) == true
            // #809: a late answer for an earlier song is dropped (CLA-320: also a failure after "Added").
            guard s.current?.track == id else { return }
            // CLA-320: "Added to Library" showed at the start; only a failure says more.
            guard shown else { return toast(result.toast) }
            if result == .failed || result == .offline { toast(LibraryAdd.failed.toast) }

        case .libraryAddStarted(let id):
            // CLA-320: Apple's add starts: "Added to Library" now, while that song still plays.
            guard s.addsRunning[id] != nil, s.current?.track == id else { return }
            s.addsRunning[id] = true
            toast(LibraryAdd.added.toast)

        case .trackRead(let id, let track):
            // Not asked for in this session, for example a read from before a sign-out.
            guard s.trackReads.contains(id) else { return }
            s.readsPending[id] = nil  // CLA-170: answered, so the words wait no more
            guard let track else { return }  // failed: the ID stays, so it is not read again
            s.trackReads.remove(id)
            keepExtra(track)

        case .resumeRead(let list, let id, let tracks): resumeRead(list, id, tracks)

        case .adopted(let id, let pl, let playing, let t, let gen):
            // CLA-331 (Codex on #895): a restored song that was not loaded yet gives way to the
            // song Spotify really plays; its Now Playing row is already on top.
            let restored = s.current != nil && s.current == s.resumeBox.value.pick
            guard s.current == nil || restored, gen == s.playGen else { return }  // a load or a newer one came first
            if s.activateGated && s.stack.first?.screen == .activate { return }  // CLA-140: nothing plays behind Activate
            // Codex on #599: after the free songs, a launch takes over only a counted song, so
            // Play cannot resume another one that Spotify holds.
            if s.payGated && !s.freeSongs.contains(id) { return }
            s.current = TrackRef(playlist: pl ?? "", track: id)  // "" is no playlist of ours
            s.heldWords = nil  // CLA-170: no earlier song
            s.isPlaying = playing; s.t = t
            if restored { s.resumeBox.value.pick = nil } else { shiftMainSelection(by: 1) }  // the new Now Playing row goes on top: keep the pick
            readIfUnknown(id)

        case .playbackFailed(let msg, let gen):
            guard s.current != nil, gen == s.playGen else { return }
            s.isPlaying = false; s.beforeLoad = nil; s.loadPending = false; s.startAskedAt = nil  // the load, if any, has ended
            if top.screen != .spotifyApp { toast(msg) }  // card BB says it there

        case .loadFailed(let msg, let gen, let stopped):
            guard s.current != nil, gen == s.playGen else { return }
            // CLA-331 (CTO on #895): the last run's song stays on screen, paused at its place, and
            // Play loads it again, on any service.
            if let started = s.resumeBox.value.started, started == s.current {
                s.resumeBox.value.started = nil
                s.resumeBox.value.pick = started
                s.isPlaying = false; s.beforeLoad = nil; s.loadPending = false; s.failedPick = nil; s.startAskedAt = nil
                if top.screen != .spotifyApp { toast(msg) }
                return
            }
            s.failedPick = s.service == .appleMusic && s.beforeLoad != nil ? s.current : nil
            // CLA-323 (Codex on #1307): a retry that fails before its queue loads nothing either, so
            // the old song stays unloaded until a load plays (`.trackChanged`) or a stop.
            s.failStopped = stopped || s.failStopped
            // Show what really plays: the track from before the load, or nothing. If Spotify
            // does not play it as shown, the engine's next report corrects it. CLA-323: a load
            // that had replaced the old queue stopped it, so the old song shows paused.
            if let before = s.beforeLoad {
                s.current = before.current; s.t = before.t; s.isPlaying = before.isPlaying && !stopped
                // CLA-331 (Codex on #895): the restored song comes back as it was, not loaded.
                if before.current == s.resumeBox.value.parked { s.resumeBox.value.pick = before.current; s.failedPick = nil }
            } else {
                s.current = nil; s.t = 0; s.isPlaying = false
                shiftMainSelection(by: -1)
                // No empty Now Playing: back to the list the load came from, with the toast there.
                if top.screen == .now && s.stack.count > 1 { s.stack.removeLast(); s.nowMode = .volume; s.overlayUntil = 0 }
            }
            s.beforeLoad = nil; s.loadPending = false; s.startAskedAt = nil
            if top.screen != .spotifyApp { toast(msg) }
        default: break
        }
    }

    /// `.tick`: every wait and hide time that is over ends here.
    /// Out of `applyPlayback`, with its own debug stack frame.
    @inline(never) private mutating func tick() {
        // CLA-338: an early Play waited its longest for the last run's song: Shuffle Songs.
        if s.resumePlayDue(at: now) {
            s.resumeBox.value.playOnRestore = false
            s.resumeBox.value.waiting = nil; s.resumeBox.value.reading = false
            shuffleSongs()
        }
        // CLA-247: Cover Flow waited its longest for the playlist list: it opens with the albums.
        if let end = s.coverFlowHoldEnd, now >= end { endCoverFlowHold(atLimit: true) }
        // Paid flow (Jason 23:50 JST 12-07): the free time ends; a locked Mac gets the pay
        // screen, which stays. A song that plays stops; it plays again after "It's yours.".
        if s.freeTimeDue(at: now) {
            settleFreeTime()
            // Codex on #621: the time ends while Settings > Sign in waits; the song stops too
            // and plays again after "It's yours.".
            if s.freeTimeUp && s.isPlaying && s.stack.contains(where: { $0.screen == .pay }) {
                s.payResume = s.current
                s.payTrack = s.current.flatMap { s.track($0) }
                stop()
            }
        }
        if s.payLockDue { payWall(resume: s.isPlaying ? s.current : nil) }
        if s.toastUntil > 0 && now > s.toastUntil { s.toast = ""; s.toastUntil = 0 }
        if s.readOverdue(at: now) {  // CLA-170: a silent read
            s.readsPending = s.readsPending.filter { now - $0.value < readWait }
        }
        // Card BA, change 195: the tip after 3 pulses, then the end after 10 s.
        if s.hint != nil && s.hintDue > 0 && now >= s.hintDue { if s.hintTip { endHint(done: true) } else { s.hintTip = true } }
        if s.namesHold > 0 && now >= s.namesHold { endHeldRead() }  // change 191: every name has shown
        if s.beatUntil > 0 && now >= s.beatUntil {  // "You’re in" moves on
            s.beatUntil = 0
            if top.screen == .loggedIn { setupNext() }
            if top.screen == .spotifyApp && s.spotifyApp == true { leaveSpotifyApp() }
            if top.screen == .premium && s.premiumFound { setupNext() }
            if top.screen == .yourMusic && s.setupDone { s.stack = [Frame(screen: .main)] }
        }
        firstRunExit()  // the iPhone's first run fades to the main menu
        if top.screen == .activate { activateTick() }
        if top.screen == .pay {
            // Codex on #621: the Mac joined while the new-version notice covered the pay screen.
            if s.activated && s.payStep != .joined { s.payStep = .joined; s.payJoinedAt = now }
            payTick()
        }
        if s.artUntil > 0 && now > s.artUntil {  // the covers follow the row
            s.artUntil = 0
            if let row = s.halfRow { s.artRow = row }
        }
        if s.artLoopUntil > 0 && now > s.artLoopUntil {  // CLA-303: the next set, after a loop
            // CLA-226 (Codex on #873): not while the phone's screen is dark. The dark copy holds
            // the covers still at the dark time; a new set would make that held cover jump.
            if env.artMoves() && !s.backlightDark { s.renewArt() } else { s.artLoopUntil = s.nextArtLoop(after: now) }
        }
        // The volume bar hides, and a slider goes back to the progress bar.
        if s.overlayUntil > 0 && now > s.overlayUntil { s.overlayUntil = 0; s.nowMode = .volume }
        if s.scrollUntil > 0 && now > s.scrollUntil { s.scrollUntil = 0 }
        if s.letterUntil > 0 && now > s.letterUntil { s.letterUntil = 0 }
        restWheelFollow()
        offlineTick()  // CLA-365
        checkBeta()
    }

    /// `.resumeRead`: the read of the last run's song ended.
    /// Out of `applyPlayback`, with its own debug stack frame.
    @inline(never) private mutating func resumeRead(_ list: String, _ id: String, _ tracks: [Track]?) {
        // CLA-331: only the read that the restore waits on (not one from before a sign-out).
        guard s.resumeBox.value.reading, let spot = s.resumeBox.value.waiting, spot.list == list, spot.track == id else { return }
        s.resumeBox.value.reading = false
        // CLA-338: an early Play: the song plays if it is found, else Shuffle Songs, as before.
        let play = s.resumeBox.value.playOnRestore
        s.resumeBox.value.playOnRestore = false
        guard let tracks else {
            s.resumeBox.value.failed = true  // tried again later
            if s.isHalf(top.screen) { s.refreshArt() }  // CLA-415: the library's covers, which waited for the song
            if play { s.resumeBox.value.waiting = nil; shuffleSongs() }
            return
        }
        s.resumeBox.value.waiting = nil
        // The song is gone from its list: nothing shows, as at a first start.
        guard let song = tracks.first(where: { $0.id == id }), s.current == nil, spot.service == s.service else {
            if s.isHalf(top.screen) { s.refreshArt() }  // CLA-415
            if play && s.current == nil { shuffleSongs() }
            return
        }
        keepExtra(song)  // its words and cover, with no change to the lists
        s.current = TrackRef(playlist: list, track: id)
        s.t = song.duration > 0 && spot.t >= song.duration ? 0 : spot.t
        s.isPlaying = false; s.heldWords = nil
        s.resumeBox.value.pick = s.current  // paused: Play loads it (`playResumePick`)
        // CLA-348: its list reads quietly later (`resumeListRead`), so the count fills in.
        if !list.isEmpty, !s.loadedTracks.contains(list) { s.resumeBox.value.list = list }
        // Codex on #895: the new Now Playing row goes on top. A row the person picked stays
        // picked; an untouched menu stays on the top row (CTO Q3).
        for f in s.stack.indices where s.stack[f].screen == .main && s.stack[f].sel > 0 { s.stack[f].sel += 1 }
        // CLA-415: the covers follow the new top row now. After `artDelay`, as for a turn of the wheel, a list
        // that lands in between gives the covers of the row that was on top before, for a moment.
        if top.screen == .main { s.artRow = s.mainRow }
        if play, let pick = s.resumeBox.value.pick {  // CLA-338: Now Playing opens, as for Play on a list
            s.nowMode = .volume
            s.stack.append(Frame(screen: .now))
            playResumePick(pick)
        } else if s.features.openPrepare, !s.payGated, !s.offline {  // CLA-438: ready before Play
            // The modes first, as in `playResumePick`, so the queue gets its order now.
            fx.append(.setShuffle(s.shuffle)); fx.append(.setRepeat(s.repeatMode))
            fx.append(.prepareAtOpen(trackID: id, context: list.isEmpty ? nil : list, at: s.t > 0 ? s.t : nil))
        }
    }
}
