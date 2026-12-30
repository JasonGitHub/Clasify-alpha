import ClasifyCore
import Foundation
// MusicKit's request and item types are not Sendable in the macOS 15 SDK. This file uses them
// only on the main actor.
@preconcurrency import MusicKit

/// Plays Apple Music inside Clasify with MusicKit's `ApplicationMusicPlayer` (CLA-103). No
/// other app opens: the spike (CLA-102, build 164) showed no Music.app window and no Dock icon.
/// It needs the build signed with the Team ID, and MusicKit access that the user gave.
///
/// MusicKit has no callback for position or track end, so it polls the player every 0.5 s
/// while it has a queue, and reports `.position`, `.trackChanged` and `.trackEnded`.
///
/// Every MusicKit call goes through `engine` (`MusicEngine`), so tests can run this class with a
/// fake player. The apps use `AppleMusicPlayer`: this class on MusicKit itself (`MusicKitEngine`).
///
/// The queue, the seek and the play log's lines are in `AppleMusicPlayer+Queue.swift`,
/// `+Seek.swift` and `+Log.swift`. The members that those files use are not `private`.
public final class EnginePlayer<Engine: MusicEngine>: Player {
    typealias Song = Engine.Song
    typealias Entry = Engine.Entry
    /// Runs reported actions. Set it once the `Store` exists.
    public var send: (Action) -> Void = { _ in } {
        didSet { if active, let percent = volume?.read() { send(.volumeReported(percent)) } }  // CLA-168
    }

    let engine: Engine
    /// CLA-365 PR B: offline with a known downloaded set (`AppState.downloadedOnly`), the set a
    /// load's queue keeps to, read from the store when the list is read; nil online. The phone
    /// sets it; on the Mac it stays nil.
    public var downloadedNow: () -> DownloadedSet? = { nil }
    /// CLA-438: why the app's open must not prepare a song now. The phone sets it.
    public var openPrepareBlock: () -> OpenPrepare.Block? = { .switchOff }
    private let openHold = OpenPrepare()
    /// The place in the song that the open set.
    private var openAt = 0.0
    /// CLA-438 (log only): when the run's first load came, and whether its line is written.
    private var firstPress: ContinuousClock.Instant?
    private var pressLogged = false
    /// The generation of the newest load, seek, next or prev. Every report carries it.
    var generation = 0
    /// Bumped by each load and stop. A load that is not the newest stops at its next step.
    var loadID = 0
    /// Set by `stop()` and cleared by the next load: nothing may play until then.
    var stopped = true
    /// A load has not reported yet. The poller then reports nothing, because the old queue's
    /// state with the new generation would end the reducer's pending load too early.
    var loading = false
    /// The newest play or pause the user asked for. A load applies it when it is ready, so a
    /// pause pressed during a load is kept.
    var wantsPlay = false
    /// Next (true) and Prev (false) pressed during a load, in order, run once the queue is ready.
    var pendingSkips: [Bool] = []
    /// The newest seek pressed during a load, run after the skips.
    var pendingSeek: Double?
    private var poller: Timer?
    /// Starts the poll timer. A test gives its own, to poll by hand.
    var startTimer: (@escaping @MainActor () -> Void) -> Timer = { poll in
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
            MainActor.assumeIsolated { poll() }
        }
    }
    /// CLA-97: a playback error happened, and no song has played since.
    private var lostControl = false
    /// What the last poll saw, so that only changes are reported.
    var lastTrack: String?
    var lastPlaying = false
    /// CLA-323: the load whose queue is in the player now (`setQueue`), nil before the first.
    var queueSetBy: Int?
    var shuffle = false
    var repeatMode = RepeatMode.off
    /// A load set a queue. Before that, nothing here touches MusicKit, so a Spotify user never
    /// starts it.
    var hasQueue = false
    /// The queued songs by their keys, to the store IDs that the library gave them. The queue's
    /// entries can carry other IDs than the library songs that we queued (build 177: a catalog
    /// ID, not checked on a Mac), so a poll finds the song by any of its keys.
    var queued = QueueMatch()
    /// CLA-168: the device's output volume (the Mac's, from the app; nil where there is none),
    /// and whether Apple Music is the active service.
    private let volume: (any OutputVolume)?
    private var active = false
    private var quietUntil = Date.distantPast
    private var settling: Task<Void, Never>?
    /// CLA-202: setting `playbackTime` blocks the main actor for a moment, and a scrub seeks on
    /// each wheel step, so a fast turn hung the iPhone (Jason 19:40 JST 12-12). The player jumps
    /// once, to the newest place, when the wheel rests `PlayerTimes.seekRest` seconds. The bar
    /// follows the wheel at once in the reducer. Polls report no position while a jump waits.
    lazy var seeks = NewestWins<Double>(wait: PlayerTimes.seekRest) { [weak self] seconds in
        // The jump is for the song that was playing at the turn: a song that ended in the wait
        // must not jump (Codex on #714).
        guard let self else { return }
        // CLA-238: while a set runs, the player's reads wait for it: the owner checks the song
        // before the set (`allowSeek`).
        guard self.hasQueue, !self.stopped, !self.loading, self.seekOwner.busy || self.nowPlaying == self.seekTrack else {
            self.log.add("scrub end: jump to \(Int(seconds)) s dropped (another song, a load or a stop)")
            self.scrub = nil
            return
        }
        self.jump(to: seconds)
    }
    /// CLA-236: when the scrub's first and last wheel steps came, and the jump that waits for
    /// `playbackTime` to reach its target, for the play log only.
    var scrub: (first: ContinuousClock.Instant, last: ContinuousClock.Instant)?
    var jumped: (target: Double, at: ContinuousClock.Instant, entry: String?)?
    /// CLA-238: setting `playbackTime` held the main actor 1-6 s on far jumps (build 26), so the
    /// owner sets it off the main actor, one set at a time.
    lazy var seekOwner = SeekOwner(
        set: engine.setTimeOffMain,
        allow: { [weak self] seconds in self?.allowSeek(seconds) ?? false },
        done: { [weak self] target, ms, dropped in self?.seekDone(target, ms: ms, dropped: dropped) })
    /// CLA-238: the poll's check after a jump, for a song that the jump lost.
    var jumpWatch: JumpWatch?
    /// The next set is the one more try after a lost song.
    var recovering = false
    /// The rebuilt queue plays when the next set lands, if the user wants play. Kept apart from
    /// `recovering`, which a new scrub clears (Codex on #737).
    var playAfterSet = false
    /// The length of the song that the running set is for, read before the set: a jump that
    /// ends the queue leaves no entry to read it from after (Codex on #737).
    var seekLength: Double?
    /// The song that the waiting jump is for: the last song that a poll reported. A song that
    /// ended before the poll saw it has a new entry, so the jump does not match it.
    var seekTrack: String?
    /// The song in the player now, by our store ID.
    var nowPlaying: String? {
        guard let entry = engine.currentEntry else {
            engine.see(nil, song: nil, track: nil)  // CLA-302: no entry, no song
            return lastTrack
        }
        return storeID(entry) ?? lastTrack
    }

    init(engine: Engine, volume: (any OutputVolume)?) {
        self.engine = engine
        self.volume = volume
    }

    /// CLA-230: the iPhone's play log (off on the Mac), and the last entry and status it got.
    let log = PlayLog.shared
    var lastLogged = ""
    /// CLA-238: when the poll first saw the queue's current entry.
    var entryStarted: ContinuousClock.Instant?

    public func load(trackID: String, context: String?, autoplay: Bool, generation: Int) {
        load(trackID: trackID, context: context, autoplay: autoplay, at: nil, generation: generation)
    }

    /// CLA-331: `at` is set as the player's place before `play()`, so no sound comes from before it.
    public func load(trackID: String, context: String?, autoplay: Bool, at: Double?, generation: Int) {
        self.generation = generation
        loadID += 1
        stopped = false
        loading = true
        wantsPlay = autoplay
        pendingSkips = []
        pendingSeek = nil
        dropSeek("a load")  // a jump in the old song
        #if os(iOS)
        lastBadge = nil  // CLA-272: the new load's song gets its report again
        #endif
        let id = loadID
        log.add("player load \(id) track \(log.song(trackID)) list \(context.map(ClasifyCore.Playlist.logName) ?? "-") autoplay \(autoplay)" + (at.map { " at \(Int($0)) s" } ?? ""))
        // CLA-438: the queue that the app's open prepared, if it is for this song and still there.
        let opened = openHold.claim(.init(track: trackID, list: context)) { [weak self] in
            guard let self else { return false }
            return self.engine.isPreparedToPlay && self.engine.currentEntry != nil && self.downloadedNow() == self.offlineSet
        }
        if firstPress == nil { firstPress = .now }
        // CLA-243: the player as the new load finds it (error 6 came after a dead queue).
        if hasQueue { log.add("player load \(id) before the new queue: \(playerNow())") }
        Task {
            // CLA-438: the song that the app's open prepared, or the load as always.
            let ready = await opened?() ?? false
            guard id == loadID else { return }
            if ready {
                queueSetBy = id
            } else {
                switch await fillQueue(id, trackID: trackID, context: context, live: { id == self.loadID }) {
                case .set: break
                case .old: return
                case .failed(let note): return fail("That song can’t play here", id: id, load: true, note: note)
                }
            }
            await start(id, trackID: trackID, at: at, opened: ready)
        }
    }

    /// What `fillQueue` did: the queue is set, a newer load or a stop came, or no song was found.
    private enum Fill { case set, old, failed(EngineNote?) }

    /// Reads the song's list (else the song) and sets the queue for load `id`. After each wait it
    /// asks `live`, and touches nothing once that is false. CLA-438: the app's open uses it too.
    private func fillQueue(_ id: Int, trackID: String, context: String?, live: @MainActor () -> Bool) async -> Fill {
        let started = ContinuousClock.now
        // CLA-202: the list first. A playlist song that is not in the library can carry an ID
        // that neither read by ID knows (seen on the iPhone), but its row in the list is the
        // song itself, with the store ID the library gave it. The read by ID is the fallback.
        var tracks: [Song]?
        if let context { tracks = await engine.songs(for: context) }
        log.add("player load \(id) list read " + (context == nil ? "none" : tracks.map { "\($0.count) songs" } ?? "failed")
            + " in \(PlayLog.ms(since: started)) ms")
        guard live() else { return .old }
        // CLA-365 PR B: offline with a known downloaded set, the queue (and so its top-ups)
        // holds the downloaded songs and the picked one only.
        let set = downloadedNow()
        if let set, let read = tracks {
            let keep = set.queueRows(read.map { (id: engine.storeID($0), catalog: engine.catalogID($0)) }, picked: trackID)
            tracks = keep.map { read[$0] }
            log.add("player load \(id) offline queue: \(keep.count) of \(read.count) songs")
        }
        (whole, offlineSet, offlineWait) = (nil, set, nil)  // CLA-396: set again below with the queue
        let list = tracks?.map { (id: engine.storeID($0), keys: engine.keys($0)) } ?? []
        if let tracks, let row = QueueMatch.row(of: trackID, in: list) {
            setQueue(tracks, ids: list.map { $0.id }, from: row, load: id)
            whole = (queueSongs, queueIDs, queueOrder)  // CLA-396: the list the offline filter starts from
            queueWhole = Array(queueSongs.indices)
            queued = QueueMatch(list)
            log.add("player load \(id) queue \(tracks.count) songs from row \(row)")
        } else {
            let found: Song?
            do {
                do {
                    found = try await engine.song(trackID)
                } catch {
                    // Library sync fix B: one more try after a read that failed, not after "not
                    // found". Only the last error goes to the timeline.
                    try? await Task.sleep(for: .seconds(PlayerTimes.retryWait))
                    guard live() else { return .old }
                    found = try await engine.song(trackID)
                }
            } catch {
                log.add("player load \(id) read by ID failed: \(Self.describe(error))")
                // Library sync fix A: a read that failed is not "not found". Its code and domain
                // go to the timeline, never its message.
                let error = error as NSError
                return .failed(.musicKitRead(code: error.code, domain: error.domain))
            }
            guard let song = found else { return .failed(nil) }
            guard live() else { return .old }
            if let tracks, let start = QueueMatch.start(of: trackID, keys: engine.keys(song), in: list) {
                setQueue(tracks, ids: list.map { $0.id }, from: start.index, load: id)
                whole = (queueSongs, queueIDs, queueOrder)  // CLA-396
                queueWhole = Array(queueSongs.indices)
                queued = QueueMatch(list)
                log.add("player load \(id) read by ID, queue \(tracks.count) songs from row \(start.index)")
            } else {
                setQueue([song], ids: [trackID], from: 0, load: id)  // not in the list: plays alone
                queued = QueueMatch([(id: trackID, keys: engine.keys(song))])
                log.add("player load \(id) read by ID, queue the one song \(PlayLog.title(engine.songTitle(song)))")
            }
        }
        return .set
    }

    /// CLA-438: gets the last run's song ready before Play, as load 0. `OpenPrepare` has the rules.
    public func prepareAtOpen(trackID: String, context: String?, at: Double?) {
        // Asked again after the list read, which can take half a second.
        let block: @MainActor () -> OpenPrepare.Block? = { [weak self] in
            guard let self, !self.hasQueue else { return .loaded }
            return self.downloadedNow() != nil ? .offline : self.openPrepareBlock()
        }
        openHold.begin(.init(track: trackID, list: context), blocked: loading ? .loaded : block()) { [weak self] live in
            guard let self, case .set = await self.fillQueue(0, trackID: trackID, context: context, live: {
                guard live() else { return false }
                guard let block = block() else { return true }
                self.log.add("open prepare: stopped, \(block.rawValue)")
                return false
            }) else { return false }
            do { try await self.engine.prepareToPlay() } catch {
                self.log.add("open prepare: \(Self.describe(error))")
                return false
            }
            guard live() else { return false }
            if self.openHold.isHeld, self.engine.status == .playing {  // no Play was pressed
                self.log.add("open prepare: the player started by itself, paused")
                self.engine.pause()
            }
            if let at { self.engine.playbackTime = at }
            self.openAt = at ?? 0
            self.log.add("open prepare: status \(self.engine.status), entries \(self.engine.entries.count)")
            self.watchOpen()
            return true
        }
    }

    /// CLA-438: while the prepared song waits for Play, one look a second for a start that the app
    /// did not ask for (`OpenPrepare.outside`).
    private func watchOpen() {
        Task { [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(1))
                guard let self, let ms = self.openHold.readyMs else { return }
                guard self.engine.status == .playing else { continue }
                let what = OpenPrepare.outside(msSinceReady: ms)
                self.log.add("open prepare: playing with no Play in the app, \(ms) ms after ready: \(what)")
                if what == .adopt { self.send(.transport(.playPause)) }
                if self.openHold.isHeld { self.engine.pause() }  // the app did not take it
                if what == .adopt { return }
            }
        }
    }

    /// Prepares and plays the queue that `setQueue` set, for load `id`, then runs what came
    /// during it: a stop, a pause, Next and Prev, a seek. CLA-233: a requeue starts its new
    /// queue here too, at `time`. CLA-438: `opened`, the app's open prepared the queue already.
    func start(_ id: Int, trackID: String, at time: Double? = nil, silentSince: ContinuousClock.Instant? = nil, opened: Bool = false) async {
        hasQueue = true  // `setQueue` set Repeat before the queue
        let preparing = ContinuousClock.now
        let song = queueSongs.indices.contains(queueFirst) ? queueSongs[queueFirst] : nil  // CLA-321 (log only)
        // CLA-321 (log only): what ran beside the prepare.
        log.add(AudioLogLines.prepareStart(load: id, readsInFlight: AppleMusicReads.catalogReadsInFlight,
                                           rereadMs: AppleMusicReads.lastReread.map { PlayLog.ms(since: $0) },
                                           network: NetworkPathLog.shared.line, app: AppActiveLog.shared.line,
                                           checkInFlight: engine.checksInFlight > 0))
        do {
            if opened { engine.setModes(repeatMode) } else { try await engine.prepareToPlay() }
            log.add("player load \(id) prepareToPlay \(PlayLog.ms(since: preparing)) ms, \(playerNow())")
            if engine.currentEntry == nil {  // CLA-326 (log only)
                log.add("player load \(id) no current entry after the prepare: status \(engine.status), "
                    + "entries \(engine.entries.count)")
            }
            guard id == loadID else { return }
            // CLA-438: the open set the place already, unless a scrub moved it since.
            let place = opened ? (abs((time ?? 0) - openAt) < 1 ? nil : time ?? 0) : time
            if let place {
                let setting = ContinuousClock.now
                engine.playbackTime = place
                log.add("player load \(id) place set \(PlayLog.ms(since: setting)) ms")  // CLA-353 (log only)
            }
            if wantsPlay {
                try await engine.play()
                #if os(iOS)
                playingHold = StartPlayingHold(load: id, at: clockNow)  // CLA-355
                #endif
            }
            log.add("player load \(id) play() " + (wantsPlay ? "ok" : "not asked") + ", \(playerNow())")
            if let silentSince { log.add("player load \(id) new queue: silent \(PlayLog.ms(since: silentSince)) ms") }
            if let song, log.isOn { log.add("player load \(id) first song kind \(engine.kind(song))") }  // CLA-352 (log only)
            if let song { Task { await self.engine.afterStart(id, song, failed: false) } }  // CLA-321 (log only), after the start
        } catch {
            log.add("player load \(id) failed: \(Self.describe(error))")
            if opened, id == loadID {  // CLA-438: the prepared queue went bad while it waited: a new one, as always
                log.add("open prepare: play failed, a new queue")
                setQueue(queueSongs, ids: queueIDs, from: queueFirst, load: id)
                syncWhole()
                return await start(id, trackID: trackID, at: time)
            }
            log.add(queueFacts())  // CLA-242
            log.add(Self.startFailed(id, ms: PlayLog.ms(since: preparing), error))  // CLA-321
            if let song { Task { await self.engine.afterStart(id, song, failed: true) } }  // CLA-321 (log only), after the failure
            // A requeue (the own Prev) is no pick: the reducer keeps the song on screen, as after
            // a failed Next (Codex on #736).
            if silentSince != nil, id == loadID { loading = false }
            return fail("That song can’t play here", id: id, load: silentSince == nil, note: .musicKitError((error as NSError).code))
        }
        guard id == loadID else {
            // stop() ran during play(), for example on a service switch: play must not go on.
            // A newer load replaces the queue itself, so stop only when nothing newer started.
            if stopped { engine.stop() }
            return
        }
        if !wantsPlay && engine.status == .playing { engine.pause() }  // paused during play()
        topUp(id, why: "start")  // CLA-242, CLA-245: the first queue is the song alone; before the skips
        let skips = pendingSkips, seek = pendingSeek
        pendingSkips = []
        pendingSeek = nil
        for (i, forward) in skips.enumerated() {
            // CLA-233: a Prev on the queue's first song goes up the list (`QueueOrder.prevRow`).
            // The skips and the seek after it go on in that new load (Codex on #736).
            if !forward, let row = ownPrevRow() {
                return await requeue(id, from: row, at: nil, why: "prev", then: Array(skips[(i + 1)...]), seek: seek)
            }
            if forward { topUp(id, why: "next") }  // CLA-245: many Nexts during the load (Codex on #745)
            if forward { _ = try? await engine.skipToNextEntry() } else { _ = try? await engine.skipToPreviousEntry() }
        }
        guard id == loadID else { return }
        if let seek { engine.playbackTime = seek }
        loading = false
        lastPlaying = wantsPlay
        if skips.isEmpty {
            lastTrack = trackID
            send(.trackChanged(trackID, playing: wantsPlay, generation: self.generation))
        } else {
            lastTrack = nil  // the first poll reports the track that the skips reached
        }
        startPolling()
        if shape != queueShape { await reorder(id) }  // CLA-233: Shuffle or Repeat changed during the load
    }

    public func pause() {
        wantsPlay = false
        moveWatch = nil  // CLA-344 (log only)
        guard hasQueue, !loading else { return }  // a load in flight applies it
        seeks.flush()  // a pause right after a turn stops at the new place
        engine.pause()
        lastPlaying = false
    }

    public func resume() {
        wantsPlay = true
        guard hasQueue, !stopped, !loading else { return }  // a load in flight applies it
        seeks.flush()  // a play right after a turn starts at the new place
        let id = loadID
        logResume(id)  // CLA-344 (log only)
        Task {
            guard id == loadID, wantsPlay else { return }  // a pause or stop came first
            do {
                let calling = ContinuousClock.now
                try await engine.play()
                // CLA-344 (log only): no player read while a seek's setter runs (`SeekOwner`).
                log.add(AudioLogLines.playReturned(ms: PlayLog.ms(since: calling),
                                                   status: seekOwner.busy ? "not read (seek)" : "\(engine.status)"))
                checkInterrupted = "play()"  // CLA-325 (log only)
            } catch {
                log.add("player play() failed: \(Self.describe(error))")
                fail("Apple Music can’t play now", id: id, load: false, note: .musicKitError((error as NSError).code))
            }
            if id != loadID && stopped { engine.stop() }  // stop() ran during play()
            else if !wantsPlay { engine.pause() }  // a pause came during play()
        }
    }

    public func stop() {
        loadID += 1  // a load or resume in flight must not report or play after this
        stopped = true
        loading = false
        wantsPlay = false
        moveWatch = nil  // CLA-344 (log only)
        heldSince = nil  // CLA-318 log: no polls run while stopped (Codex on #865)
        dropSeek("a stop")
        if openHold.drop(), !hasQueue { engine.stop() }  // CLA-438: a prepared song goes too
        guard hasQueue else { return }
        engine.stop()
        poller?.invalidate()
        poller = nil
        lastTrack = nil
        lastPlaying = false
    }

    public func next(generation: Int) {
        self.generation = generation
        dropSeek("a next")  // the jump was in the song that we leave
        if loading { pendingSkips.append(true); pendingSeek = nil; return }  // the load runs it
        guard hasQueue else { return }
        topUp(loadID, why: "next")  // CLA-245: before the skip, so it does not reach the queue's end
        skip(forward: true)  // the next poll reports the new track
    }

    public func prev(generation: Int) {
        self.generation = generation
        dropSeek("a prev")
        if loading { pendingSkips.append(false); pendingSeek = nil; return }  // the load runs it
        guard hasQueue else { return }
        // CLA-233: the queue starts at the picked song, so Prev on it goes up the list here.
        if let row = ownPrevRow() {
            let id = loadID
            Task { await requeue(id, from: row, at: nil, why: "prev") }
            return
        }
        skip(forward: false)
    }

    /// CLA-245: a skip of the user's own, with a play log line: whether it worked, how long it
    /// took, the player before and after, and how long after the last top-up it came.
    private func skip(forward: Bool) {
        lastSkipAt = .now
        let name = forward ? "next" : "prev", before = playerNow(), added = lastAddAt.map { "\(PlayLog.ms(since: $0)) ms" } ?? "-"
        Task {
            let started = ContinuousClock.now
            do {
                if forward { try await engine.skipToNextEntry() } else { try await engine.skipToPreviousEntry() }
                checkInterrupted = name  // CLA-325 (log only)
                log.add("\(name): skip ok in \(PlayLog.ms(since: started)) ms, \(before) -> \(playerNow()), last add \(added) ago")
            } catch {
                log.add("\(name): skip failed \(Self.describe(error)) in \(PlayLog.ms(since: started)) ms, "
                    + "\(before) -> \(playerNow()), last add \(added) ago")
            }
        }
    }

    public func setShuffle(_ on: Bool) {
        shuffle = on
        applyModes()
        // CLA-233: our own order changes, after the effects that came with this one: a play
        // sends Shuffle and Repeat right before its load, and then the load's new queue is enough.
        let id = loadID
        Task { await reorder(id) }
    }

    public func setRepeat(_ mode: RepeatMode) {
        repeatMode = mode
        applyModes()
        let id = loadID
        Task { await reorder(id) }  // CLA-233: Repeat All with Shuffle off wraps to the list's top
    }

    public func seek(to seconds: Double, generation: Int) {
        self.generation = generation
        if loading { pendingSeek = seconds; return }  // the load runs it
        guard hasQueue else { return }
        seekTrack = lastTrack  // the song that the reducer last heard of, so the one on screen
        recovering = false  // a new jump of the user's own
        let now = ContinuousClock.now
        // CLA-236: no jump waits, so this step starts a scrub (a skip or a load drops the old one).
        let first = seeks.value == nil ? now : scrub?.first ?? now
        // CLA-238: where the song was, its length and how long it has played here. A set that
        // runs makes reads wait, so there is no line then.
        if seeks.value == nil && !seekOwner.busy {
            log.add("scrub start at \(Int(engine.playbackTime)) s of \(length(engine.currentEntry)), "
                + "song started \(entryStarted.map { "\(PlayLog.ms(since: $0)) ms" } ?? "-") ago")
        }
        scrub = (first, now)
        seeks.ask(seconds)  // one jump when the wheel rests
    }

    /// CLA-168: MusicKit has no volume control on the Mac (`MPVolumeView` does not work with
    /// `ApplicationMusicPlayer`), so the wheel sets the Mac's own output volume. The reports of
    /// our own writes wait until the wheel rests for `PlayerTimes.settle` seconds, then the real
    /// volume is reported once: a late echo of an older step must not move the bar back.
    public func setVolume(_ percent: Int) {
        volume?.write(percent)
        quietUntil = Date.now.addingTimeInterval(PlayerTimes.settle)
        settling?.cancel()
        settling = Task { [weak self] in
            try? await Task.sleep(for: .seconds(PlayerTimes.settle))
            guard !Task.isCancelled, let self, self.active, let percent = self.volume?.read() else { return }
            self.send(.volumeReported(percent))
        }
    }

    /// CLA-168: Apple Music is the active service (or not). Active, the bar follows the Mac's
    /// volume: now, and on each change by the volume keys, the menu bar or a new output device.
    public func setActive(_ on: Bool) {
        active = on
        settling?.cancel()
        if on {
            volume?.onChange = { [weak self] percent in self?.heard(percent) }
            volume?.start()
        } else {
            volume?.stop()
        }
    }

    private func heard(_ percent: Int) {
        guard active, Date.now >= quietUntil else { return }
        send(.volumeReported(percent))
    }

    private func applyModes() {
        guard hasQueue else { return }
        engine.setModes(repeatMode)
    }

    /// CLA-233: the list that the queue plays, in list order, with the store IDs of its songs;
    /// the row that the queue starts with; and the shape of its order.
    var queueSongs: [Song] = []
    var queueIDs: [String] = []
    var queueFirst = 0
    var queueShape = QueueOrder.Shape(shuffle: false, repeatMode: .off)
    var queueSetAt = ContinuousClock.now
    /// CLA-242: the queue's whole order, as rows of `queueSongs`, and how many of its rows are in
    /// the player's queue. The first queue is the picked song alone (`QueueOrder.startWindow`);
    /// CLA-245: `topUp` adds `QueueOrder.topUpStep` more right after it plays, and again each
    /// time the song nears the queue's end.
    var queueOrder: [Int] = []
    var queueQueued = 0
    /// CLA-396: the list and order of the last load's queue, which the offline filter starts
    /// from each time; the downloaded set the queue holds now (nil: not filtered); and since
    /// when the filter waits for MusicKit's entries (`QueueOrder.settle`).
    var whole: (songs: [Song], ids: [String], order: [Int])?
    /// CLA-396: the whole-list row of each row of the queue's list (all rows at a load; the kept
    /// ones after the filter). By row, as a list can hold a song twice (Codex on #1152).
    var queueWhole: [Int] = []
    var offlineSet: DownloadedSet?
    var offlineWait: ContinuousClock.Instant?
    /// CLA-243: an add or a reorder waits for MusicKit to show the entries that we queued
    /// (`QueueOrder.settle`): the load it is for, when the wait started, and the count last
    /// logged. The poll tries again. A newer load or a stop ends it.
    var addWait: (id: Int, since: ContinuousClock.Instant, seen: Int)?
    var reorderWait: (id: Int, since: ContinuousClock.Instant, seen: Int)?
    /// CLA-243: when the last add wrote the entries, until the next poll logs how long after it
    /// came: a poll late by seconds means the write held the main thread (build 31: 4 s).
    var addedAt: ContinuousClock.Instant?
    /// CLA-245: the last top-up and the last skip of the user's own, for the play log.
    var lastAddAt: ContinuousClock.Instant?
    private var lastSkipAt: ContinuousClock.Instant?

    /// CLA-326 (log only): the load whose "no current entry" top-up line is written.
    var noEntryLogged: Int?

    /// Reports with the newest generation: a Next or Prev during the load moved it on.
    /// CLA-203: `note` is MusicKit's error, for the problem timeline: only its number (and,
    /// for a failed song read, its domain); nil when the song was not found (no error).
    func fail(_ message: String, id: Int, load: Bool, note: EngineNote? = nil) {
        log.add("player fail \(id)\(id == loadID ? "" : " (old load)"): \(message)")
        guard id == loadID else { return }
        if !load && offlineSkip() { return }  // CLA-396: offline, the next downloaded song plays instead
        if let note { send(.note(note)) }
        // CLA-323: a load that set its queue before it failed replaced the old one: nothing plays.
        let oldStopped = load && LoadFailure.oldSongStopped(queueSetBy: queueSetBy, failed: id)
        if load {  // else the old queue, if any, plays on and reports again
            loading = false
            if oldStopped { dropDeadQueue(id) } else if hasQueue && !wantsPlay { engine.pause() }  // the user paused during the load
        }
        send(load ? .loadFailed(message, generation: generation, stopped: oldStopped) : .playbackFailed(message, generation: generation))
        if !load {  // CLA-97: back at the next play
            lostControl = true
            send(.controlLost(.appleMusicError))
        }
    }

    /// CLA-323: the failed load's queue cannot play, and the old one is gone. It is stopped and
    /// no poll, skip or top-up acts on it; the store shows the old song paused, and Play loads
    /// again. `loadID` stays, so a late answer of this load still finds it current.
    private func dropDeadQueue(_ id: Int) {
        log.add("player load \(id) failed after its queue was set: queue stopped, \(playerNow())")
        engine.stop()
        poller?.invalidate()
        poller = nil
        hasQueue = false
        lastTrack = nil
        lastPlaying = false
    }

    /// CLA-318 (log only): when polls started to be skipped, and why.
    private var heldSince: (at: ContinuousClock.Instant, why: String)?
    private func held(_ why: String) {
        if heldSince == nil { heldSince = (.now, why) }
    }

    private func startPolling() {
        guard poller == nil else { return }
        poller = startTimer { [weak self] in self?.poll() }
    }

    private func poll() {
        guard !stopped else { return }  // stop() also ends the timer; this is a second guard
        guard !loading else { return held("loading") }
        guard !seekOwner.busy else { return held("seek") }  // CLA-238: reads wait for the set; the bar keeps the wheel's place
        if let heldSince {  // CLA-318 (log only): polls were skipped for more than 2 s
            if PlayLog.ms(since: heldSince.at) > 2000 { log.add("poll was held \(PlayLog.ms(since: heldSince.at)) ms (\(heldSince.why))") }
            self.heldSince = nil
        }
        let status = engine.status
        let playing = status == .playing
        if playing, let press = firstPress, !pressLogged {  // CLA-438 (log only): the run's first song
            pressLogged = true
            log.add("press to playing \(PlayLog.ms(since: press)) ms (a look each 500 ms), open prepare \(openHold.used)")
        }
        logInterrupted(status)  // CLA-325 (log only)
        watchMove(status)  // CLA-344 (log only)
        logEntries(status)  // CLA-352 (log only)
        if let watch = jumpWatch {  // CLA-238: before the queue's end, which a lost song also looks like
            let entry = engine.currentEntry
            let verdict = watch.check(lost: entry == nil || status == .stopped, now: entry.flatMap(storeID),
                                      time: engine.playbackTime, ms: PlayLog.ms(since: watch.at))
            switch verdict {
            case .wait: break
            case .done: jumpWatch = nil
            case .recover: return recover(watch)
            case .fail:
                jumpWatch = nil
                log.add("seek lost the song again after the new queue: playback failed")
                lastPlaying = false
                return fail("That song can’t play here", id: loadID, load: false)
            }
        }
        if lastPlaying && status == .stopped && offlineSkip() { return }  // CLA-396: a song that cannot play offline
        if lastPlaying && status == .stopped {  // the queue ran out; Repeat All and One never end
            // CLA-245: what the queue looked like, and how long after our own skip and top-up.
            log.add("poll stopped at the queue's end: \(playerNow()), \(queueQueued) of \(queueOrder.count) queued, "
                + "last skip \(lastSkipAt.map { "\(PlayLog.ms(since: $0)) ms" } ?? "-") ago, "
                + "last add \(lastAddAt.map { "\(PlayLog.ms(since: $0)) ms" } ?? "-") ago")
            if log.isOn {  // CLA-352 (log only): when the player last played, and what the queue holds now
                log.add("poll stopped: last playing poll "
                    + (playingPoll.map { "\(PlayLog.ms(since: $0.at)) ms ago at \(Int($0.time)) s" } ?? "none")
                    + ", kinds \(kept(engine.entries))")
            }
            lastPlaying = false
            return send(.trackEnded(generation: generation))
        }
        // CLA-243: how long after the add this poll came (every 0.5 s when the main thread is free).
        if let addedAt {
            self.addedAt = nil
            log.add("poll \(PlayLog.ms(since: addedAt)) ms after the top up, \(playerNow())")
        }
        offlineFilter(loadID)  // CLA-396: before the top-up, so it adds downloaded songs only
        // CLA-245: a top-up near the queue's end, or one that waits for MusicKit's entries.
        topUp(loadID, why: "poll")
        if reorderWait?.id == loadID {
            let id = loadID
            Task { await reorder(id) }
        }
        // A song that we did not queue (none should come) keeps the last one: never report an
        // ID that the library did not give.
        let track = nowPlaying  // CLA-302: also keeps or clears the playing entry's song
        let reported = reportedPlaying(status)  // CLA-355: the mark and the lock card only
        logChange(status)
        logQuality()
        logJump()
        if let track, track != lastTrack || reported != lastPlaying {
            if track != lastTrack { dropSeek("another song") }  // the song changed: drop the old song's jump
            lastTrack = track
            lastPlaying = reported
            send(.trackChanged(track, playing: reported, generation: generation))
        }
        #if os(iOS)
        if let track { reportBadge(track) }  // CLA-272: after the song change, so the store has it as current
        #endif
        if playing && lostControl {  // CLA-97
            lostControl = false
            send(.controlBack)
        }
        // CLA-202: while a jump waits, the old place must not pull the bar back.
        if playing && seeks.value == nil { send(.position(engine.playbackTime, generation: generation)) }
    }

    /// CLA-355: right after `play()` returned, MusicKit says "paused" for up to ~1.5 s. On the
    /// iPhone the poll reports "playing" then, at most `StartPlayingHold.limit`, so the play mark
    /// and the lock card do not flip to pause and back. Any other status, our own pause, a new
    /// load or a stop ends the hold at once. `.position` stays on the real status.
    private var playingHold: StartPlayingHold?

    private func reportedPlaying(_ status: MusicKit.MusicPlayer.PlaybackStatus) -> Bool {
        let playing = status == .playing
        #if os(iOS)
        guard let hold = playingHold else { return playing }
        let kind: StartPlayingHold.Status = playing ? .playing : status == .paused ? .paused : .other
        switch hold.check(kind, load: loadID, wantsPlay: wantsPlay, stopped: stopped, at: clockNow) {
        case .reportPlaying: return true
        case .over: playingHold = nil
        case .timedOut(let ms):
            playingHold = nil
            log.add("player load \(hold.load) still paused \(ms) ms after play() ok")  // CLA-355, for CLA-352
        }
        #endif
        return playing
    }

    /// CLA-344 (log only): at a Play, the player's state and what ran beside it, then a watch for
    /// the first move of the song's time (`PlayMoveWatch`). Only reads; a pause, a new load or a
    /// stop ends the watch with no line.
    var moveWatch: PlayMoveWatch?
    private let clockStart = ContinuousClock.now
    var clockNow: Double { Double(PlayLog.ms(since: clockStart)) / 1000 }

    /// CLA-352 (log only): the entry count that the last poll saw, or our own last change to the
    /// queue, for this load; and the last poll that saw the player playing (its time in the song).
    var seenEntries: (id: Int, count: Int)?
    var playingPoll: (at: ContinuousClock.Instant, time: Double)?
    /// CLA-352 (log only): the IDs of the songs that this queue got from us, in memory only and
    /// never logged, to count kept entries whose song came back under another ID.
    var addedIDs: Set<String> = []

    /// CLA-325 (log only): a call that returned with no error, for the next poll to check.
    var checkInterrupted: String?
    var wasInterrupted = false

    var lastQualityEntry: String?
    var lastQuality: QualityLine?

    #if os(iOS)
    /// CLA-272: reports the quality mark of the playing song (`.audioBadge`) when it or the song
    /// changes, not at each poll. MusicKit's quality, mapped by its case to the four marks.
    private func reportBadge(_ track: String) {
        let report = AudioBadgeReport(Self.badge(engine.audioVariant), track: track)
        guard report != lastBadge else { return }
        lastBadge = report
        // CLA-318 (log only): the mark, and how long after the poll first saw the entry. No IDs.
        log.add("badge sent: \(report.badge.map { "\($0)" } ?? "none"), "
            + "\(entryStarted.map { "\(PlayLog.ms(since: $0)) ms" } ?? "-") after the entry started")
        send(.audioBadge(report.badge, track: track))
    }
    private var lastBadge: AudioBadgeReport?

    /// CLA-272: only these four show; lossy stereo, spatial audio and others show no mark.
    static func badge(_ variant: AudioVariant?) -> AudioBadge? {
        switch variant {
        case .lossless?: .lossless
        case .highResolutionLossless?: .hiResLossless
        case .dolbyAtmos?: .dolbyAtmos
        case .dolbyAudio?: .dolbyAudio
        default: nil
        }
    }
    #endif

    /// The store ID of the song that a queue entry plays, or nil if it is not one that we queued.
    /// CLA-302: it keeps the entry's song with that store ID for the library add
    /// (`AppleMusicReads.playing`); an entry with no song or no match clears it.
    func storeID(_ entry: Entry) -> String? {
        if let song = engine.songOf(entry), let id = queued.id(for: engine.keys(song)) {
            engine.see(entry, song: song, track: id)
            return id
        }
        engine.see(entry, song: nil, track: nil)
        // Not resolved yet, or no known key: the title and artist that the entry shows.
        return engine.subtitle(entry).flatMap { queued.id(title: engine.entryTitle(entry), artist: $0) }
    }
}

/// The player's waits, in seconds (a generic class cannot hold static values).
private enum PlayerTimes {
    /// Before the one more try of a song read that failed (library sync fix B).
    static let retryWait = 1.0
    /// After the last volume step (CLA-168).
    static let settle = 0.5
    /// After the last seek step (CLA-202).
    static let seekRest = 0.2
}
