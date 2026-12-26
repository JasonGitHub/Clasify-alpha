import Foundation

/// #1170 (Jason's build OKs 01:07 and 01:18 JST 12-23): the album screen of the iPhone Duo's
/// inner display, held wide (`PhoneScreen.wide`). It works by touch, with no wheel, over the same
/// albums as Cover Flow (`coverFlowAlbums`). Its state lives beside the stack: the outer display's
/// screens stay as they are, and show again after a fold (plan F2, F8).
public struct InnerAlbums: Equatable, Sendable {
    /// The album in the middle, by ID, so a library change keeps it. Nil: the first album.
    public internal(set) var middle: String?
    /// A finger on the strip: the place where it came down and the covers it moved since (+ =
    /// toward the first album, as `.flowDrag`'s travel).
    public internal(set) var drag: InnerDrag?
    /// The glide to the middle album after a lift (or a tap on a side cover).
    public internal(set) var glide: CoverFlowSpring?
    /// The middle album is open: its cover on the left page, its songs on the right.
    public internal(set) var open = false
    /// The albums list read that the inner screen started (`fetch`), as a loading frame holds it:
    /// the read's token, and its failure, which shows "Can't Reach Apple Music".
    public internal(set) var load: InnerLoad?
    /// F4: the album was open at the fold, so the next unfold keeps it in the middle (closed).
    public internal(set) var keepMiddle = false
    /// The open move after a tap, a close or a page lift: the fold's place from 0 (closed) to
    /// 1 (open), toward `open`.
    public internal(set) var move: CoverFlowSpring?
    /// A finger on the song page: the fold's place, 0 closed to 1 open.
    public internal(set) var page: Double?
    /// F3: a song was picked here since the unfold, so a fold shows Now Playing on the outer.
    public internal(set) var picked = false
    /// The songs read of an entry that opened (or whose bar Play was pressed) before its songs
    /// were read, as the front's song panel reads them (`fetch(.albumPanel)`).
    public internal(set) var songs: InnerSongRead?
    /// #1256: a finger on the bar's progress line.
    public internal(set) var line: InnerLineDrag?
    /// #1259 way B: the songs read of the album that rested in the middle, before it opened.
    public internal(set) var early: InnerSongRead?
    /// #1259 way B: the entries read early this session (once each, also after a failure).
    public internal(set) var earlyTried: Set<String> = []
    /// #1259 way B: the strip's last finger action or middle change: its rest counts from here.
    public internal(set) var movedAt = 0.0

    public init() {}
}

/// #1256: a finger on the bar's progress line: the song it holds, the song's place when the drag
/// began, and the place the line shows now (seconds).
public struct InnerLineDrag: Equatable, Sendable {
    public var track: TrackRef, start: Double, t: Double
}

public struct InnerDrag: Equatable, Sendable {
    public var start: Double, travel: Double
}

public struct InnerLoad: Equatable, Sendable {
    public var token: Int
    public var failed = false
    /// When the read started: with no network it shows Can't Reach after `AppState.loadLimit`,
    /// as the front's lists do (CLA-365).
    public var since = 0.0
    /// #1292 (log only): the 10 s load limit cut it (`AppState.innerReadCut`), not a failed answer.
    public var cut = false
}

/// The songs read of one entry (`InnerAlbums.songs`): the entry, the read's token, its failure,
/// and whether its first song plays when it comes (the bar's Play, as the front's list start).
public struct InnerSongRead: Equatable, Sendable {
    public var list: String
    public var token: Int
    public var failed = false
    public var plays = false
    /// When the read started: with no network, Can't Reach after `AppState.loadLimit`.
    public var since = 0.0
    /// #1259: the read ran `AppState.loadLimit` with the network: the page shows the songs known
    /// so far (its late answer still fills it).
    public var long = false
    /// #1292 (log only): the 10 s load limit cut it (`AppState.innerSongsCut`).
    public var cut = false
}

/// What the open entry's song page shows.
public enum InnerPageLook: Equatable, Sendable {
    /// Its songs (or none: an empty list).
    case songs
    /// Its songs are being read, and none is known yet.
    case loading
    /// Its songs read failed. Opening it again reads again.
    case cantReach
}

/// What the inner display shows (spec "Other states").
public enum InnerLook: Equatable, Sendable {
    /// Today's screen: not the inner display held wide, not Apple Music, signed out, or a screen
    /// that takes the whole device (pay, the ended beta: neither reaches the phone).
    case today
    /// #1265 (Jason's build OK 02:37 JST 12-24): setup is not done. "Welcome to myPod" / "Close
    /// your iPhone to set up." on the empty strip, no button, no bar; no touch does anything.
    /// Setup stays on the outer display.
    case welcome
    /// #1265 (Jason's build OK 02:38 JST 12-24): setup done and Apple Music access turned off.
    /// "Access Is Off" / "Turn it on in Settings.", Open Settings, no bar.
    case accessOff
    /// The albums list was never read: empty covers with a passing light.
    case loading
    /// The read failed: "Can't Reach Apple Music", Try Again.
    case cantReach
    /// Read, with no album: "No Albums Yet", Open Apple Music.
    case noAlbums
    /// Offline, with no downloaded album: "No Downloaded Albums", Open Apple Music (Jason's
    /// build OK 02:32 JST 12-23).
    case noDownloads
    case albums
}

/// The mock's motion (`flow.js`): every number in one place, pinned by a test.
public enum InnerStripPhysics {
    /// Past an end, the strip moves this part of the finger's travel.
    public static let give = 0.35
    /// A lift goes to the album nearest to where the strip would be this long later.
    public static let lead = 0.3
    /// The glide: a critically damped spring, w 12 per second.
    public static let glideResponse = 2 * Double.pi / 12
    /// #1259 way B: the rest before an album in the middle reads its songs, and the glide's time
    /// to come to rest (w 12: under 2 % of one cover left after 0.5 s).
    public static let restRead = 0.3, glideSettle = 0.5
    /// The album's opening and closing: w 10.5 per second.
    public static let openResponse = 2 * Double.pi / 10.5
    /// Points of finger travel for one cover, and for the whole fold of the song page.
    public static let pointsPerCover = 165.0, pointsPerFold = 400.0
    /// A page swipe lifted under this (with `closeLead` seconds of its speed) closes the album.
    public static let closeBelow = 0.62, closeLead = 0.18

    /// The strip's place while a finger drags it: like `CoverFlowSwipe.pos`, but it gives past the ends.
    /// The place before the ends' give that `pos` turns into `shown` (its inverse with no travel).
    public static func unGiven(_ shown: Double, count: Int) -> Double {
        let last = Double(max(count - 1, 0))
        if shown < 0 { return shown / give }
        if shown > last { return last + (shown - last) / give }
        return shown
    }

    public static func pos(start: Double, travel: Double, count: Int) -> Double {
        let last = Double(max(count - 1, 0))
        let q = start - travel
        if q < 0 { return q * give }
        if q > last { return last + (q - last) * give }
        return q
    }

    /// #1248: where the finger keeps cover `d` places from the strip's place, in design points from
    /// the center: within the first side place the cover's own x (`InnerStripPose`, eased), so the
    /// cover under the finger stays under it; past it one place per `first` points, as the front
    /// Cover Flow moves one cover per `flowFirst`. Rises with `d` (slope at least `step`).
    public static func fingerX(_ d: Double, in m: InnerMeasures) -> Double {
        let a = abs(d), s: Double = d < 0 ? -1 : 1
        guard a <= 1 else { return s * m.first * a }
        let k = a
        return s * (m.first * (0.6 * k + 1.8 * k * k - 1.4 * k * k * k) + m.step * (k * k * k - k * k))
    }

    /// The slope of `fingerX` at `d`, in design points per place.
    public static func fingerSlope(_ d: Double, in m: InnerMeasures) -> Double {
        let k = abs(d)
        guard k <= 1 else { return m.first }
        return m.first * (0.6 + 3.6 * k - 4.2 * k * k) + m.step * (3 * k * k - 2 * k)
    }

    /// #1248: the strip's travel in places (`.flowDrag`) for a finger moved `dx` design points
    /// (+ right) since it came down with the strip at `start` on cover `under`: the cover under
    /// the finger moves with it (`fingerX`). Cost: closed form past the first side place, else
    /// at most 40 halvings of a cubic (well under 10 µs a touch).
    public static func travel(forFinger dx: Double, start: Double, under: Int, in m: InnerMeasures) -> Double {
        if dx == 0 { return 0 }  // a finger that has not moved leaves the strip exactly where it was
        let d0 = Double(under) - start, goal = fingerX(d0, in: m) + dx
        // `fingerX(d0 + t)` rises with t: find t with it at `goal`.
        if abs(goal) >= m.first { return (goal < 0 ? -1 : 1) * abs(goal) / m.first - d0 }
        var lo = -1 - d0, hi = 1 - d0  // fingerX(d0 + lo) = -first, fingerX(d0 + hi) = first
        for _ in 0..<40 where hi - lo > 1e-9 {
            let mid = (lo + hi) / 2
            if fingerX(d0 + mid, in: m) < goal { lo = mid } else { hi = mid }
        }
        return (lo + hi) / 2
    }

    /// #1248: the lift's speed in places a second (+ toward the last) for a finger at `speed`
    /// design points a second (+ right) with the strip moved `travel` from `start` on cover
    /// `under`: the glide's first frame moves that cover at the finger's speed.
    public static func velocity(forFinger speed: Double, start: Double, under: Int, travel: Double, in m: InnerMeasures) -> Double {
        -speed / fingerSlope(Double(under) - start + travel, in: m)
    }

    /// The album a lift at `place` with `velocity` (covers a second, + toward the last) glides to.
    public static func target(place: Double, velocity: Double, count: Int) -> Int {
        let ahead = (place + velocity * lead).rounded()
        return Int(min(max(ahead, 0), Double(max(count - 1, 0))))
    }
}

extension AppState {
    /// #1170: what the inner display shows now.
    public var innerLook: InnerLook {
        guard phoneScreen == .wide else { return .today }
        switch phoneStage {
        case .notPhone, .hidden: return .today
        // #1265: the Duo's inner display never draws the front screen before setup is done, nor
        // its Access Is Off screen (the album screen's own looks; the mask holds them wide).
        case .notSetUp: return .welcome
        case .neverAsked: return .welcome  // #1287: as at first run, the outer asks
        case .accessOff: return .accessOff
        case .checking: return .loading  // #1278: the album screen's loading look, no read yet
        case .ready:
            if !isLoaded(.coverFlow) { return inner.load?.failed == true ? .cantReach : .loading }
            guard coverFlowAlbums.isEmpty else { return .albums }
            return isOffline ? .noDownloads : .noAlbums
        }
    }

    /// The album screen shows on the inner display (any look but today's screen).
    public var innerShows: Bool { innerLook != .today }

    /// #1184: the album screen may show here, whatever the window's shape: the app may turn on
    /// its side (`SidewaysMask`). A phone, set up, signed in to Apple Music, on the main menu's
    /// stack with no access-off, pay, beta-ended or no-songs screen. First run and access not
    /// allowed stay upright. `innerLook` is this plus the `.wide` window, so the two never differ,
    /// except the inner display's own looks (`innerHoldsWide`, and the login check's loading, #1278).
    public var sidewaysAllowed: Bool { phoneStage == .ready }

    /// #1265: setup is done and Apple Music access was turned off: the phone shows Access Is Off
    /// at the bottom of its stack (`.accessDenied` signs out and starts the stack there).
    var innerAccessOff: Bool { phoneStage == .accessOff }

    /// #1265: the inner display shows a look of its own though the album screen may not show
    /// (welcome before setup is done, Access Is Off after it), so the app turns only wide there
    /// too (`PhoneScreen.turning(holdsWide:)`). Phones stay upright in these states.
    public var innerHoldsWide: Bool {
        switch phoneStage {
        case .notSetUp, .neverAsked, .accessOff, .checking: return true
        case .notPhone, .hidden, .ready: return false
        }
    }

    /// #1287 (Jason's OK 15:24 JST 12-24): set up, but this iPhone was never asked for Apple Music
    /// access (a new phone). The launch's restore never asks and fails, so the login screen is at
    /// the bottom (`.restored` ok false); on the phone a refused access goes to Access Is Off
    /// instead. The open Duo shows the welcome look; the login on the outer display asks.
    var innerNeverAsked: Bool { phoneStage == .neverAsked }

    /// #1278: set up, the stored login is checked behind the main menu (at launch, CLA-120, and
    /// after `.accountChanged`): not signed in until `.restored`, which can wait on the network.
    /// The open Duo shows the album screen's loading look there, held wide; it reads nothing and
    /// shows no bar until the check signs in (`innerReadIfNeeded`, `innerBar`).
    var innerChecking: Bool { phoneStage == .checking }

    /// Debt clean-up A: the phone's stage for the inner display and the turn, computed once from
    /// the platform, setup, the login and the stack. `innerLook`, `sidewaysAllowed`,
    /// `innerHoldsWide`, `innerAccessOff`, `innerNeverAsked` and `innerChecking` all read it.
    /// The stages cannot overlap (each needs another bottom screen or login state); the order of
    /// the checks is the order `innerLook` had.
    var phoneStage: PhoneStage {
        guard platform == .phone else { return .notPhone }
        guard setupDone else { return .notSetUp }
        let bottom = stack.first?.screen
        // #1287: never asked for Apple Music access on this iPhone: the login is at the bottom.
        if !restoring && !signedIn && bottom == .login { return .neverAsked }
        // #1265: access turned off: Access Is Off at the bottom.
        if bottom == .accessOff { return .accessOff }
        let hidden = stack.contains(where: { Self.innerHides.contains($0.screen) })
        // #1278: the stored login is checked behind the main menu.
        if restoring && !signedIn && service == .appleMusic && bottom == .main && !hidden { return .checking }
        // #1184: signed in to Apple Music, on the main menu's stack, nothing hides the album screen.
        if signedIn && service == .appleMusic && bottom == .main && !hidden { return .ready }
        return .hidden
    }

    /// Screens that keep today's screen on the inner display.
    static let innerHides: [Screen] = [.accessOff, .pay, .betaEnded, .noSongs]

    /// The middle album's index in `coverFlowAlbums` (0 when its album is gone or none was set).
    public var innerIndex: Int {
        guard let id = inner.middle else { return 0 }
        return coverFlowAlbums.firstIndex { $0.id == id } ?? 0
    }

    /// The middle album (nil with no album).
    public var innerAlbum: Album? {
        let albums = coverFlowAlbums
        return albums.isEmpty ? nil : albums[min(innerIndex, albums.count - 1)]
    }

    /// `.select` is Try Again now: the screen's Can't Reach, or the open page's.
    var innerRetries: Bool { innerLook == .cantReach || (inner.open && innerPage == .cantReach) }

    /// Designer 2 (12-23): a status toast shows inside the bar (song and artist give way to it
    /// for its 1.8 s), the front's toast and timer. No bar: no toast.
    public var innerToast: String? {
        guard innerShows, innerBar != nil, !toast.isEmpty else { return nil }
        return toast
    }

    /// The middle entry's song page: its songs, or the wait for them, or a failed read.
    public var innerPage: InnerPageLook {
        guard let id = innerAlbum?.id, let read = inner.songs, read.list == id else { return .songs }
        // #1259 (Jason's BUILD OK 15:57 JST 12-24): while the whole list is read, the wait shows,
        // also when some of its songs are in the library, so the rows do not grow under the eye.
        // Offline, after a failed read, or after 10 s, the songs known so far show; Can't Reach
        // only when none is known. Codex on the Core set: songs read since (the outer's panel,
        // after a fold) beat an old failure.
        // Codex on 7952133: the whole list came another way (the outer's panel) while this read runs.
        if isLoaded(.albumPanel(album: id)) { return .songs }
        let known = !tracks(in: id).isEmpty
        if read.failed { return known ? .songs : .cantReach }
        return known && (read.long || offline || isOffline) ? .songs : .loading
    }

    /// #1259 way B (the CTO's call): the album in the middle has rested `InnerStripPhysics.restRead`
    /// (no finger, its glide over) and its songs were never read, nor tried early: the next tick
    /// reads them (`ReducerRun.innerEarlyRead`). One read at a time (also the open's own, unless it failed), online
    /// only, never on an open album.
    func innerEarlyReadDue(at now: Double) -> Bool {
        guard innerShows, innerLook == .albums, signedIn, !inner.open, inner.drag == nil,
            inner.early == nil, inner.songs?.failed ?? true, !offline, !isOffline, offlineBox.value.path != false,
            let id = innerAlbum?.id, !inner.earlyTried.contains(id), !isLoaded(.albumPanel(album: id)) else { return false }
        let rest = inner.movedAt + (inner.glide == nil ? 0 : InnerStripPhysics.glideSettle)
        return now - rest >= InnerStripPhysics.restRead
    }

    /// #1259: the open album's songs read has run `loadLimit` with the network, and some of its
    /// songs are known: the next tick shows them (`ReducerRun.innerSongsLong`).
    func innerSongsLongDue(at now: Double) -> Bool {
        guard let read = inner.songs, !read.failed, !read.long, now - read.since >= Self.loadLimit else { return false }
        return !tracks(in: read.list).isEmpty
    }

    /// The open album's fold at time `t`: 0 closed, 1 open (the sleeve and the song page).
    public func innerFold(at t: Double) -> Double {
        if let p = inner.page { return p }
        if let m = inner.move { return min(max(m.pos(at: t), 0), 1) }
        return inner.open ? 1 : 0
    }

    /// The song the bar shows: the one that plays or the last run's (paused, CLA-331). With
    /// none, the middle album's first song (spec 7), but not while loading. No bar: nil.
    public var innerBar: TrackRef? {
        let look = innerLook
        guard look == .albums || look == .loading, signedIn else { return nil }  // #1278: none during the login check
        if let current { return current }
        guard look == .albums, let album = innerAlbum, let first = innerFirstSong(album.id) else { return nil }
        return TrackRef(playlist: album.id, track: first)
    }

    /// The first song of album `id` that can play (no missing file).
    func innerFirstSong(_ id: String) -> String? { tracks(in: id).first { !$0.missing }?.id }

    /// The Cover Flow entry of the song that plays: its playlist when Cover Flow shows it, else
    /// its album.
    var innerPlayingAlbum: String? {
        guard let ref = current else { return nil }
        if coverFlowIndex[ref.playlist] != nil { return ref.playlist }
        return track(ref).flatMap(coverFlowAlbumID)
    }

    /// The strip's place at time `t` (the reducer's clock): under the finger, gliding, or at rest.
    /// #1240 (Codex on #1238): the album in the middle at `t`, the place rounded (the ends' give
    /// stays on the first or last). A tap on it opens it (`applyInnerFlow`); during a glide it is
    /// not yet `innerIndex`, the glide's end. The tap's click and tap use the same compare.
    public func innerMiddle(at t: Double) -> Int {
        let count = coverFlowAlbums.count
        return Int(min(max(innerPlace(at: t), 0), Double(max(count - 1, 0))).rounded())
    }

    public func innerPlace(at t: Double) -> Double {
        let count = coverFlowAlbums.count
        if let d = inner.drag { return InnerStripPhysics.pos(start: d.start, travel: d.travel, count: count) }
        // The glide's target is always the middle album's place when it started: count from the
        // middle album's place now, so a library change that moves the album moves the glide too.
        if let g = inner.glide { return Double(innerIndex) + g.pos(at: t) - g.target }
        return Double(innerIndex)
    }
}

/// Debt clean-up A: the phone's stage (`AppState.phoneStage`).
enum PhoneStage: Equatable, Sendable {
    /// Not the phone app (the Mac): nothing of the inner display.
    case notPhone
    /// Setup is not done: the welcome look, held wide.
    case notSetUp
    /// #1287: set up, never asked for access on this iPhone: the welcome look, held wide.
    case neverAsked
    /// #1265: set up, access turned off: Access Is Off, held wide.
    case accessOff
    /// #1278: set up, the stored login is being checked: the loading look, held wide.
    case checking
    /// #1184: the album screen may show (`sidewaysAllowed`).
    case ready
    /// Anything else: today's screen, upright.
    case hidden
}
