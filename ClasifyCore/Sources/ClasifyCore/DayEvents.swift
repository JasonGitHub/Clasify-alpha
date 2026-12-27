import Foundation

/// CLA-97: counts today's music and features, and sends `day_active` for a day that ended.
/// A day starts with its first count, so an action with nothing to count changes nothing.
/// The parts run in this order, which some of them need.
func dayEvents(_ s: inout AppState, _ action: Action, _ b: BeforeEvents, now: Double, in timeZone: TimeZone) -> [Effect] {
    var run = DayRun(&s, action, b, now: now, in: timeZone)
    run.countOpenViewsOverMidnight(&s)
    run.countCutSong(&s)
    run.countMusic(&s)
    run.countOutsideMusic(&s)
    run.countWindowAndInput(&s)
    // At a quit no report comes after, so the day that waits ends now.
    _ = run.roll(&s, now, force: run.quit)
    run.countFeatures(&s)
    run.sendToday(&s)
    run.closeLaunch(&s)
    run.saveToday(&s)
    return run.fx
}

/// One run of `dayEvents` for one action: what its parts share. Each part is a method that is not
/// inlined, with a stack frame of its own (reducer stack limit). The state stays the caller's
/// (`inout`), so nothing copies it.
struct DayRun {
    let action: Action, b: BeforeEvents, now: Double, timeZone: TimeZone
    var fx: [Effect] = []
    var quit = false, openSeconds: Double?
    /// CLA-205: a part of the day goes out now, if today is still the day of `now` (else the day
    /// before waits for the next report, as at midnight, and goes out whole).
    var part = false

    init(_ s: inout AppState, _ action: Action, _ b: BeforeEvents, now: Double, in timeZone: TimeZone) {
        self.action = action; self.b = b; self.now = now; self.timeZone = timeZone
        if case .willQuit(let seconds) = action { (quit, openSeconds) = (true, seconds) }
        if case .daySend = action {
            s.daySendAt = now + daySendEvery
            part = s.today.map { $0.day == DayUse.at(now, in: timeZone).day } ?? false
        }
    }

    mutating func send(_ s: inout AppState, _ day: DayUse) {
        s.dayPartSent = day.day
        fx.append(.track(.dayActive(day, service: day.service ?? s.service, color: s.color, body: s.bodyOn ? s.shownBody : nil,
                                    settings: DaySettings(clicker: s.clicker, menuBar: s.menuBar))))
    }

    /// The part goes out: it has use, or (Codex on #535) it is only window time of a day that
    /// already sent a part, so the window seconds of the parts still add up to the day.
    static func worth(_ day: DayUse, partSent: Int?) -> Bool { day.hadUse || (day.visible > 0 && day.day == partSent) }

    /// Ends the day before `t`'s day: `day_active` for it, if it had any use. While music plays
    /// with an open interval, the day ends at the next position report or the pause, which
    /// split the interval at midnight first (Codex on #348): so each day goes out once, whole.
    mutating func roll(_ s: inout AppState, _ t: Double, force: Bool = false) -> (day: Int, weekday: Int, band: Int) {
        let at = DayUse.at(t, in: timeZone)
        let open = s.isPlaying && s.dayPlayAt != nil
        if let old = s.today, old.day < at.day, force || !open {
            if Self.worth(old, partSent: s.dayPartSent) { send(&s, old) }
            s.today = nil; s.dayTrack = nil  // the first song of a new day counts again
        }
        return at
    }

    mutating func count(_ s: inout AppState, at t: Double, force: Bool = false, _ change: (inout DayUse, Int) -> Void) {
        let at = roll(&s, t, force: force)
        if var today = s.today, at.day < today.day {
            // That day already went out (for example after the clock moved). Its part goes to
            // this day's night band, so no time is lost (Jason: no silent data loss).
            change(&today, 0)
            s.today = today
            return
        }
        var d = s.today ?? DayUse(day: at.day, weekday: at.weekday)
        change(&d, at.band)
        s.today = d
    }

    /// Counts an open 3D view from where it was counted up to `t`, at most `view3DLimit` from its
    /// open. Each part goes to its own day, as music does.
    mutating func settle(_ s: inout AppState, _ view: View3D, upTo t: Double) {
        guard let start = s.viewOpen[view] else { return }
        var from = s.viewCounted[view] ?? start
        let stop = min(t, start + view3DLimit), i = view.index
        while from < stop {
            let end = min(stop, DayUse.nextBand(after: from, in: timeZone)), part = end - from
            if let old = s.today, old.day < DayUse.at(from, in: timeZone).day, s.isPlaying && s.dayPlayAt != nil {
                s.pendingViews[i] += part  // the day before waits for the next report
            } else {
                count(&s, at: from) { d, _ in d.views[i] += part }
            }
            from = end
        }
        s.viewCounted[view] = max(s.viewCounted[view] ?? start, stop)
    }

    @inline(never) mutating func countOpenViewsOverMidnight(_ s: inout AppState) {
        // Codex on #352: views open over midnight first count their part of each day before, all
        // views up to one midnight before the next, so each day goes out once, whole.
        if !s.viewOpen.isEmpty, let today = s.today, today.day < DayUse.at(now, in: timeZone).day {
            let last = DayUse.startOfDay(now, in: timeZone)
            let from = s.viewOpen.map { s.viewCounted[$0.key] ?? $0.value }.min() ?? last
            var midnight = DayUse.startOfDay(from, in: timeZone)
            repeat {
                midnight = min(last, DayUse.startOfDay(midnight + 26 * 3600, in: timeZone))  // the next midnight
                for view in View3D.allCases { settle(&s, view, upTo: midnight) }
            } while midnight < last
        }
    }

    @inline(never) mutating func countCutSong(_ s: inout AppState) {
        // CLA-186, `songs_cut`: the counted song ended by itself (the engine moved on, stopped at
        // the end, or failed) under `cutLimit` after its start. `dayPosition` and the time since
        // that report say how far it got. A skip, seek or new pick (a new `playGen`), a pause or a
        // service switch first drops `dayPosition`, so their end never counts. A song shorter than
        // `cutLimit` does not count; one with no known length does.
        var ended = false
        switch action {
        case .trackChanged(let id, _, let gen): ended = gen == b.gen && id != s.dayTrack
        case .trackEnded(let gen), .playbackFailed(_, let gen): ended = gen == b.gen
        default: break
        }
        // Any end drops `dayPosition`, so it is always the counted song's (`dayTrack`).
        if ended, b.playing, let track = s.dayTrack, let at = s.dayPlayAt, let t = s.dayPosition, t + max(0, now - at) < cutLimit {
            let length = s.track(TrackRef(playlist: s.current?.playlist ?? "", track: track))?.duration ?? 0  // 0: not known
            // The cut goes to the day of the song's last report: an end just after midnight, with
            // the music stopped, would roll that day out first (Codex on #474).
            if length == 0 || length >= cutLimit {
                count(&s, at: at) { d, _ in d.songsCut += 1 }
                // CLA-203: the cut song as its own event too (the Store adds the timeline and the cap).
                let pos = Int((t + max(0, now - at)).rounded(.down))
                fx.append(.track(.songCut(pos: pos, len: length > 0 ? Int(length.rounded()) : nil, service: s.service)))
            }
        }
        if ended || s.playGen != b.gen || s.service != b.service || (b.playing && !s.isPlaying) { s.dayPosition = nil }
    }

    @inline(never) mutating func countMusic(_ s: inout AppState) {
        // CLA-209: a Mac sleep ends the open interval of music. The first report after the wake
        // starts a new one, so the sleep never counts, also when a player's place moved by the clock.
        if case .note(.sleep) = action { (s.dayPlayAt, s.dayPosition) = (nil, nil) }
        if b.played, s.isPlaying, let current = s.current {
            if let last = s.dayPlayAt, now > last {
                // A long gap on the same track counts the music that played in it, as the position
                // moved: App Nap can slow the reports while myPod is hidden. After a Mac sleep this
                // can count too much, by at most the rest of one track. Another track, or a
                // position that went back: at most `dayGapLimit`.
                let wall = now - last
                var add = min(wall, dayGapLimit)
                if wall > dayGapLimit, s.dayTrack == current.track, let from = s.dayPosition, b.position > from {
                    add = min(wall, b.position - from)
                }
                // The time goes to the band and the day of each part (Codex on #348).
                var t = now - add
                while t < now {
                    let end = min(now, DayUse.nextBand(after: t, in: timeZone)), from = t
                    count(&s, at: t, force: true) { d, band in d.bands[band] += end - from }
                    t = end
                }
            }
            (s.dayPlayAt, s.dayPosition) = (now, b.position)
            _ = roll(&s, now, force: true)
            if s.dayTrack != current.track {
                s.dayTrack = current.track
                let (shuffle, repeating) = (s.shuffle, s.repeatMode != .off)
                count(&s, at: now) { d, _ in
                    d.songs += 1
                    if shuffle { d.songsShuffle += 1 }
                    if repeating { d.songsRepeat += 1 }
                }
            }
            let service = s.service
            count(&s, at: now) { d, _ in d.service = service }
        } else if !s.isPlaying && s.dayPlayAt != nil {
            s.dayPlayAt = nil
        }
    }

    @inline(never) mutating func countOutsideMusic(_ s: inout AppState) {
        // CLA-203: music that the Spotify app on this Mac plays while myPod is not in control.
        // The time since the last report goes to the day of this one, at most `outsideGapLimit`.
        // A quit ends it.
        var outsideNow: Bool?, outsideSong = false
        if case .outsideMusic(let playing, let song) = action { (outsideNow, outsideSong) = (playing, song) }
        if quit { outsideNow = false }
        if part, s.outsideAt != nil { outsideNow = true }  // CLA-205: its time up to now goes in this part
        if let playing = outsideNow {
            if let at = s.outsideAt, now > at {
                let add = min(now - at, outsideGapLimit)
                count(&s, at: now) { d, _ in d.outsideSeconds += add }
                s.launchUse.outsideSeconds += add
            }
            if outsideSong { count(&s, at: now) { d, _ in d.outsideSongs += 1 } }
            s.outsideAt = playing ? now : nil
        }
    }

    /// The 3D views that close, the window report, the menu bar clicks and the ways of input.
    @inline(never) mutating func countWindowAndInput(_ s: inout AppState) {
        // Jason 23:58 JST: the time of each 3D view, from its open to its close, at most
        // `view3DLimit` (a window left open). A quit closes them all.
        if case .view3D(let view, open: false) = action {
            settle(&s, view, upTo: now)
            (s.viewOpen[view], s.viewCounted[view]) = (nil, nil)
        }
        // CLA-162: the time since the last window report goes to that report's area and screen, at
        // most `windowGapLimit`. Near midnight up to that much can go to the new day.
        var windowReport = quit || part  // CLA-205: the window's time up to now goes in this part
        if case .window = action { windowReport = true }
        if windowReport, let spot = s.windowSpot, let last = s.windowAt, now > last {
            let add = min(now - last, windowGapLimit)
            count(&s, at: now) { d, _ in
                d.areas[spot.area] += add
                d.screens[spot.screenKey, default: 0] += add
                d.screenCount = max(d.screenCount, spot.screens)
            }
        }
        if case .window(let spot) = action { (s.windowSpot, s.windowAt) = (spot, now) }
        if part, s.windowSpot != nil { s.windowAt = now }  // the next report counts from here
        // CLA-201: each menu bar icon click, shown or hidden, also in setup. While the day before
        // waits for the next music report (just after midnight), a click goes to that day.
        if case .menuBarClick = action { count(&s, at: now) { d, _ in d.menuBarClicks += 1 } }
        // CLA-97 (Jason 15:55 JST 12-04): how the person gave input. Not in `hadUse`: these counts
        // alone send no `day_active`, and they go out with the next part or day that does. Not in
        // the saved copy's change test either, so a wheel step writes nothing: they save with the
        // next other change, a pause or a quit.
        if case .inputUsed(let way) = action { count(&s, at: now) { d, _ in d.inputs[way.index] = min(d.inputs[way.index] + 1, inputCap) } }
        if quit {
            (s.windowSpot, s.windowAt) = (nil, nil)
            for view in View3D.allCases { settle(&s, view, upTo: now) }
            (s.viewOpen, s.viewCounted) = ([:], [:])
        }
    }

    @inline(never) mutating func countFeatures(_ s: inout AppState) {
        var used: Set<Feature> = b.used.map { [$0] } ?? []
        if case .view3D(let view, open: true) = action {
            if s.viewOpen[view] == nil { s.viewOpen[view] = now }
            used.insert(view.feature)
        }
        if s.top.screen == .coverFlow { used.insert(.coverFlow) }
        // CLA-373: a change in a Settings group (the phone's Music, Screen, Wheel) counts too.
        let onSettings: Bool = if case .settingsGroup = b.screen { true } else { b.screen == .settings }
        if onSettings && s.settings.choices != b.choices { used.insert(.settings) }
        if let old = s.today, old.day < DayUse.at(now, in: timeZone).day {
            // The day before still waits for the next report: a feature used now belongs to the new
            // day, so it waits too (Codex on #348).
            s.pendingFeatures.formUnion(used)
        } else {
            used.formUnion(s.pendingFeatures)
            s.pendingFeatures = []
            if !used.isSubset(of: s.today?.features ?? []) { count(&s, at: now) { d, _ in d.features.formUnion(used) } }
            if s.pendingViews.contains(where: { $0 > 0 }) {
                let views = s.pendingViews
                s.pendingViews = [0, 0, 0]
                count(&s, at: now) { d, _ in for i in views.indices { d.views[i] += views[i] } }
            }
        }
    }

    /// `day_active` at a quit, and the part of each `daySendEvery`.
    @inline(never) mutating func sendToday(_ s: inout AppState) {
        // CLA-182 (Jason 16:33 JST 11-24): a normal quit sends today's numbers now, so a person who
        // does not come back still counts. Today then starts again from zero: a second run on the
        // same day sends only the rest, and the two events add up to the day. Known limit (CTO): a
        // song that plays on over a quit and a restart on the same day counts once in each run.
        if quit, let today = s.today, Self.worth(today, partSent: s.dayPartSent) {
            send(&s, today)
            s.today = DayUse(day: today.day, weekday: today.weekday)
        }
        // CLA-205: every `daySendEvery`, the same as at a quit: the part goes out, and the counts
        // start again from zero, so the parts of a day add up to the day. Open 3D views count up to
        // now first. `dayTrack` stays, so a song that plays on is not counted again. Music since the
        // last position report counts at the next report, in the next part.
        if part {
            for view in View3D.allCases where s.viewOpen[view] != nil { settle(&s, view, upTo: now) }
            if let today = s.today, Self.worth(today, partSent: s.dayPartSent) {
                send(&s, today)
                s.today = DayUse(day: today.day, weekday: today.weekday)
            }
        }
    }

    @inline(never) mutating func closeLaunch(_ s: inout AppState) {
        countLaunch(&s, action, b, now: now, quit: quit)
        // CLA-186: `app_closed`, in the same batch as that `day_active`. Only the kind of screen.
        if quit {
            fx.append(.track(.appClosed(minutes: openSeconds.map { max(0, $0) / 60 }, screen: s.top.screen.eventName,
                                        service: s.service, use: s.launchUse)))
        }
    }

    @inline(never) mutating func saveToday(_ s: inout AppState) {
        // Jason 23:07 JST: the saved copy follows about once a minute, and at each other change,
        // a pause and a quit. A crash while music plays can lose up to 1 minute of the day.
        let saved = s.savedToday, today = s.today
        let minute: (DayUse?) -> Int? = { $0.map { Int($0.seconds / 60) } }
        let changed = saved?.day != today?.day || saved?.songs != today?.songs || saved?.features != today?.features
            || saved?.service != today?.service || minute(saved) != minute(today) || saved?.views != today?.views
            || saved?.visible != today?.visible || saved?.songsCut != today?.songsCut || saved?.menuBarClicks != today?.menuBarClicks
            || saved?.outsideSongs != today?.outsideSongs || saved?.outsideSeconds != today?.outsideSeconds  // CLA-203 (Codex on #526)
        if changed || (b.playing && !s.isPlaying) || quit { s.savedToday = today }
    }
}

/// CLA-203: counts this launch's play use for `app_closed` (`LaunchUse`). Not inlined, so
/// `dayEvents`'s stack frame stays small (reducer stack limit).
@inline(never) func countLaunch(_ s: inout AppState, _ action: Action, _ b: BeforeEvents, now: Double, quit: Bool) {
    var use = s.launchUse
    // CTO: a start or a stop by any way (myPod, a song pick, another device, the end of the list).
    // A loss of control counts in `stops_*`, and the quit's own stop is not a pause. The failure
    // that comes with a loss is part of it (Codex on #531): Spotify sends it just after
    // `.controlLost`, Apple Music just before.
    if !b.playing && s.isPlaying { use.plays += 1 }
    let failStop: Bool
    if case .playbackFailed = action { failStop = b.playing && !s.isPlaying } else { failStop = false }
    switch action {
    case .controlLost, .willQuit: break
    case .playbackFailed where failStop && b.lossOpen: break  // Spotify: the loss came first
    default: if b.playing && !s.isPlaying { use.pauses += 1 }
    }
    switch action {
    case .next, .prev: if s.current != nil { use.skips += 1 }
    case .controlLost where !b.lossOpen && s.controlLostAt != nil:
        if use.lastFailStop { use.pauses -= 1 }  // Apple Music: the failure just before was this loss
        if b.playing || use.lastFailStop { use.stopsPlaying += 1 } else { use.stopsPaused += 1 }
    default: break
    }
    use.lastFailStop = failStop && !b.lossOpen
    // A pause runs from the music's stop to its next start, or to the quit.
    if b.playing && !s.isPlaying { use.pausedAt = now }
    if let at = use.pausedAt, (!b.playing && s.isPlaying) || quit {
        use.longestPause = max(use.longestPause, now - at)
        use.pausedAt = nil
    }
    if use != s.launchUse { s.launchUse = use }
}
