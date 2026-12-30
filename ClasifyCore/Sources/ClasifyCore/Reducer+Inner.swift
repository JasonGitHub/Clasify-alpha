import Foundation

/// #1170: the Duo inner display's album screen in the reducer. Each part in its own function,
/// so `reduce`'s debug stack frame does not grow (CLA-187).
extension ReducerRun {
    /// The finger on the inner strip: the same actions as on Cover Flow (`.flowDrag`, `.flowLift`,
    /// `.flowTap`), with the mock's motion (`InnerStripPhysics`): the strip gives past the ends, a
    /// lift glides to one album, a tap on a side cover brings it to the middle and a tap on the
    /// middle one opens it. `.flowStep` is Cover Flow's coast only: the inner glide has no steps.
    @inline(never) mutating func applyInnerFlow() {
        let albums = s.coverFlowAlbums, count = albums.count
        // Loading, Can't reach and No albums take no swipe and no opening.
        guard s.innerLook == .albums, count > 0 else { s.inner.drag = nil; s.inner.glide = nil; return }
        func middle(_ index: Int) { s.inner.middle = albums[clamp(index, 0, count - 1)].id }
        if case .flowDrag = action { s.inner.movedAt = now }  // #1259 way B: the rest starts again
        if case .flowLift = action { s.inner.movedAt = now }
        if case .flowTap = action { s.inner.movedAt = now }
        switch action {
        case .flowDrag(let travel):
            guard !s.inner.open else { return }  // an open album: its page takes the finger
            // Codex on #1250: a finger that catches the strip past an end starts from the place
            // that gives the shown place, so the end's give is not applied twice.
            let start = s.inner.drag?.start ?? InnerStripPhysics.unGiven(s.innerPlace(at: now), count: count)
            s.inner.glide = nil
            // #1260: a finger on the strip ends the cover's close (its spring's last part): while
            // it ran, the screen drew the middle cover as the sleeve, still in the middle, so the
            // strip moved but its middle cover jumped when the spring rested.
            s.inner.move = nil
            s.inner.drag = InnerDrag(start: start, travel: travel)
            middle(Int(InnerStripPhysics.pos(start: start, travel: travel, count: count).rounded()))
        case .flowLift(let velocity):
            guard let drag = s.inner.drag else { return }
            let place = InnerStripPhysics.pos(start: drag.start, travel: drag.travel, count: count)
            // #1248: a lift with no speed on an album's own place (a tap beside the covers) ends
            // with the strip where it is: no glide.
            if velocity == 0, place == place.rounded(), (0..<count).contains(Int(place)) {
                s.inner.drag = nil
                middle(Int(place))
                return
            }
            let target = InnerStripPhysics.target(place: place, velocity: velocity, count: count)
            s.inner.drag = nil
            s.inner.glide = CoverFlowSpring(at: place, speed: velocity, target: Double(target), now: now,
                                            response: InnerStripPhysics.glideResponse)
            middle(target)
        case .flowTap(let index):
            guard !s.inner.open, albums.indices.contains(index) else { return }
            let place = s.innerPlace(at: now), speed = s.inner.glide?.speed(at: now) ?? 0
            s.inner.drag = nil
            if index == Int(min(max(place, 0), Double(count - 1)).rounded()) {
                // The middle one opens, from rest (or again, from where its closing is). The tapped
                // entry is the middle first, so its songs read (Codex on #1181: during a glide
                // the old target was still `middle`).
                s.inner.glide = nil
                middle(index)
                innerOpen(true)
            } else {
                // #1260: a tap on a side cover ends the cover's close too (see `.flowDrag`): while
                // it ran, the screen drew the tapped album as the sleeve, fixed in the middle.
                s.inner.move = nil
                s.inner.glide = CoverFlowSpring(at: place, speed: speed, target: Double(index), now: now,
                                                response: InnerStripPhysics.glideResponse)
            }
            middle(index)
        default: break
        }
    }

    /// The open album, its song page and the bar (spec 4 to 7).
    @inline(never) mutating func applyInnerAlbum() {
        if action == .openMusicApp {  // No Albums Yet's button
            if s.innerLook == .noAlbums || s.innerLook == .noDownloads { fx.append(.openMusicApp) }
            return
        }
        if action == .openSettings {  // #1265: Access Is Off's button, as the outer screen's row
            if s.innerLook == .accessOff { fx.append(.openPrivacy) }
            return
        }
        guard s.innerLook == .albums, let album = s.innerAlbum else { return }
        switch action {
        case .albumClose:
            if s.inner.open { innerOpen(false) }
        case .pageDrag(let progress):
            guard s.inner.open else { return }
            s.inner.move = nil
            s.inner.page = min(max(progress, 0), 1)
        case .pageLift(let velocity):
            guard let p = s.inner.page else { return }
            let ahead = p + velocity * InnerStripPhysics.closeLead
            s.inner.page = nil
            s.inner.open = ahead >= InnerStripPhysics.closeBelow  // a short swipe goes back open
            s.inner.move = CoverFlowSpring(at: p, speed: velocity, target: s.inner.open ? 1 : 0, now: now,
                                           response: InnerStripPhysics.openResponse)
        case .songTap(let row):
            let songs = s.tracks(in: album.id)
            guard s.inner.open, songs.indices.contains(row) else { return }
            innerPlay(album.id, songs[row])
        case .barPlay:
            barPlay(album)
        case .barSongTap:
            barSongTap(album)
        default: break
        }
    }

    @inline(never) private mutating func barPlay(_ album: Album) {
        // Nothing played yet: the bar's song, the middle album's first. Else the bar's Play is
        // the lock card's key (`.transport(.playPause)`). An entry with no song known yet (a
        // playlist not read) reads first, and its first song plays when it comes, as the
        // front's Cover Flow start does. An album's songs from the albums list play at once.
        guard s.current == nil else { return }
        if let song = s.tracks(in: album.id).first(where: { !$0.missing }) { return innerPlay(album.id, song) }
        innerReadSongs(album.id, plays: true)
    }

    @inline(never) private mutating func barSongTap(_ album: Album) {
        // The bar's song goes to its album; in the middle already, it opens.
        let albums = s.coverFlowAlbums
        guard let id = s.innerPlayingAlbum ?? (s.current == nil ? album.id : nil),
            let index = albums.firstIndex(where: { $0.id == id }) else { return }
        if id == album.id {
            s.inner.drag = nil; s.inner.glide = nil
            if !s.inner.open { innerOpen(true) }
            return
        }
        if s.inner.open || s.inner.page != nil { innerOpen(false) }
        s.inner.drag = nil
        s.inner.glide = CoverFlowSpring(at: s.innerPlace(at: now), speed: s.inner.glide?.speed(at: now) ?? 0,
                                        target: Double(index), now: now, response: InnerStripPhysics.glideResponse)
        s.inner.middle = id
        s.inner.movedAt = now  // #1259 way B
    }

    /// The albums list was never read and no read of the inner screen runs: it reads it, as
    /// the front's Cover Flow does (`fetch`), with its own token in `inner.load` (CTO point 1 of
    /// 01:20 JST 12-23: the same read and answers, no frame on the stack).
    @inline(never) mutating func innerReadIfNeeded() {
        // #1278: during the login check (signed out) nothing reads; `.restored` signs in, and the
        // read starts after that action.
        guard s.innerLook == .loading, s.signedIn, s.inner.load == nil else { return }
        s.tok += 1
        s.inner.load = InnerLoad(token: s.tok, since: now)
        fetch(.coverFlow)
    }

    /// Can't Reach's Try Again (`.select`, the front's retry): the loading look and the read
    /// again; on the open page whose songs did not come (Designer 2, 12-23), its songs read again.
    mutating func innerRetry() {
        if s.innerLook == .cantReach {
            s.inner.load = nil
            return innerReadIfNeeded()
        }
        guard s.inner.open, s.innerPage == .cantReach, let id = s.innerAlbum?.id else { return }
        innerReadSongs(id, plays: false)
    }

    /// The answer of the inner screen's read (`.tracksLoaded` with its token): a failure shows
    /// Can't Reach; the list itself is kept by `.tracksLoaded` as for any read.
    mutating func innerReadAnswered(ok: Bool) {
        s.inner.load?.failed = !ok
    }

    /// Entry `id`'s songs were not read yet (`.albumPanel`, as the front's song panel): reads
    /// them, once, and true. A read that runs for it is kept (`plays` added); a failed one reads
    /// again. Read before: false, and an old copy reads again quietly, as the front's panel.
    @discardableResult mutating func innerReadSongs(_ id: String, plays: Bool) -> Bool {
        let panel = Screen.albumPanel(album: id)
        if s.isLoaded(panel) {
            if let read = s.inner.songs, read.list == id, read.failed { s.inner.songs = nil }  // its songs came another way
            refreshIfStale(panel)
            return false
        }
        if let read = s.inner.songs, read.list == id, !read.failed {
            if plays { s.inner.songs?.plays = true }
            return true
        }
        // #1259 way B: its early read runs: the page waits for that one, with no second read.
        if let early = s.inner.early, early.list == id {
            s.inner.songs = InnerSongRead(list: id, token: early.token, plays: plays, since: now)
            s.inner.early = nil  // Codex on 7358760: the token is the open's now; a cut read is not taken again
            return true
        }
        s.tok += 1
        s.inner.songs = InnerSongRead(list: id, token: s.tok, plays: plays, since: now)
        fetch(panel)
        return true
    }

    /// #1259 way B: on `.tick`, the album that rested in the middle reads its songs, once.
    mutating func innerEarlyRead() {
        guard s.innerEarlyReadDue(at: now), let id = s.innerAlbum?.id else { return }
        s.tok += 1
        s.inner.early = InnerSongRead(list: id, token: s.tok, since: now)
        s.inner.earlyTried.insert(id)
        fetch(.albumPanel(album: id))
    }

    /// #1259: on `.tick`, a songs read that ran `loadLimit` with the network shows the known songs.
    mutating func innerSongsLong() {
        if s.innerSongsLongDue(at: now) { s.inner.songs?.long = true }
    }

    /// The answer of an entry's songs read: a failure shows Can't Reach on its page; with the
    /// bar's Play waiting, its first song plays when that entry is still in the middle.
    /// A read that the offline limit cut still fills its page with a late good answer, as the
    /// front's lists do (CTO Q8), and plays nothing: the person saw Can't Reach.
    mutating func innerSongsAnswered(ok: Bool) {
        guard let read = s.inner.songs else { return }
        guard ok else { s.inner.songs?.failed = true; return }
        s.inner.songs = nil
        guard read.plays, !read.failed, s.current == nil, s.innerLook == .albums, s.innerAlbum?.id == read.list,
            let song = s.tracks(in: read.list).first(where: { !$0.missing }) else { return }
        innerPlay(read.list, song)
    }

    /// The album opens (`open`) or closes from where its fold is now, at the speed it has.
    /// An entry that opens reads its songs when they were never read.
    mutating func innerOpen(_ open: Bool) {
        if open, let id = s.innerAlbum?.id { innerReadSongs(id, plays: false) }
        let p = s.innerFold(at: now), speed = s.inner.move?.speed(at: now) ?? 0
        s.inner.page = nil
        s.inner.open = open
        s.inner.move = CoverFlowSpring(at: p, speed: speed, target: open ? 1 : 0, now: now, response: InnerStripPhysics.openResponse)
    }

    /// A song picked on the inner screen plays as from the front's song panel (offline: the
    /// toast; a missing file: its toast), with no Now Playing: the page stays open (spec 5).
    mutating func innerPlay(_ list: String, _ song: Track) {
        if s.offline { return toast(offlineStart) }
        if song.missing { return toast(missingFile) }
        // Codex on #1179: a start or a shuffle that the outer asked for and that waits for its
        // read is replaced by this pick, so the late read opens its list and plays nothing.
        s.startToken = nil; s.shuffleToken = nil; s.startOnCovers = false
        play(list, song.id, showsNow: false)
        // F3: a song that plays from here (not the pay screen's stop) shows Now Playing at the fold.
        if s.current == TrackRef(playlist: list, track: song.id) { s.inner.picked = true }
    }

    /// `.screenShape`: the phone's window shape. Out of `applySession`, whose large debug frame
    /// with the fold's work came near the 512 KB of a macOS test thread (#1179, CLA-187).
    @inline(never) mutating func applyScreenShape() {
        guard case .screenShape(let shape) = action else { return }
        guard s.platform == .phone, s.phoneScreen != shape else { return }
        let wasWide = s.phoneScreen == .wide
        s.phoneScreen = shape
        if wasWide != (shape == .wide) { innerFolded(open: shape == .wide) }
        // The rows that show change (6 <-> 5): each two-line list keeps its selected row in view.
        let rows = s.features.twoLineRows
        for i in s.stack.indices {
            switch s.stack[i].screen {
            case .tracks, .albums: s.stack[i].off = clamp(s.stack[i].off, s.stack[i].sel - rows + 1, s.stack[i].sel)
            default: break
            }
        }
    }

    /// The window became the inner display held wide (`open`), or stopped being it (a fold, or
    /// the inner display turned upright). Plan F1, F4, F5, F7 (accepted 01:13 JST 12-23).
    @inline(never) mutating func innerFolded(open: Bool) {
        if open { unfolded() } else { folded() }
    }
    @inline(never) private mutating func unfolded() {
        let albums = s.coverFlowAlbums
        s.inner.drag = nil; s.inner.glide = nil; s.inner.open = false
        s.inner.move = nil; s.inner.page = nil; s.inner.picked = false
        // F4: an album that was open at the fold is in the middle again, closed.
        if s.inner.keepMiddle { s.inner.keepMiddle = false; return }
        // F1: the playing song's album; nothing played: the front's last Cover Flow album.
        // Designer 2 (12-23): the playlist when the song plays from one on the strip; else the
        // song's album, by `coverFlowAlbumID` (a playlist or Favorite Songs song, Codex on #1188).
        let playing = s.innerPlayingAlbum
        let pick = [playing, s.coverFlowAlbum].compactMap { $0 }.first { id in albums.contains { $0.id == id } }
        s.inner.middle = pick
        s.inner.movedAt = now  // #1259 way B: an unfold rests from here
    }
    @inline(never) private mutating func folded() {
        let albums = s.coverFlowAlbums
        // F5: a swipe or a glide stops on the nearest album; F4: an open album closes.
        if !albums.isEmpty && (s.inner.drag != nil || s.inner.glide != nil) {
            let last = Double(albums.count - 1)
            let place = min(max(s.innerPlace(at: now), 0), last)
            s.inner.middle = albums[Int(place.rounded())].id
        }
        // F5: a page swipe or an open move stops at the nearer end.
        if s.inner.page != nil || s.inner.move != nil { s.inner.open = s.innerFold(at: now) >= 0.5 }
        s.inner.keepMiddle = s.inner.open
        s.inner.drag = nil; s.inner.glide = nil; s.inner.open = false
        s.inner.move = nil; s.inner.page = nil
        // F3 (Jason 01:13 JST 12-23): a song picked here: the outer shows Now Playing over
        // the screen it had, and MENU goes back to it.
        if s.inner.picked, s.current != nil, s.top.screen != .now {
            // Codex on #1179 (CTO 12-23): never over a list that still loads, whose read
            // would be dropped under Now Playing: that list goes, so MENU shows the one under it.
            while s.top.loading && s.stack.count > 1 { s.stack.removeLast() }
            s.nowMode = .volume
            s.stack.append(Frame(screen: .now))
        }
        s.inner.picked = false
    }
}
