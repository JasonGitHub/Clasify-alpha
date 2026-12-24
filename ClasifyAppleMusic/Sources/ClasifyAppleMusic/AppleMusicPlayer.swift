import ClasifyCore
import Foundation
#if os(iOS)
import AVFoundation  // CLA-255: the audio route for the play log's quality line. Its AudioToolbox has a C type
// `MusicPlayer` too, so this file names MusicKit's as `MusicKit.MusicPlayer`.
#endif
// MusicKit's request and item types are not Sendable in the macOS 15 SDK. This file uses them
// only on the main actor.
@preconcurrency import MusicKit

/// Plays Apple Music inside Clasify with MusicKit's `ApplicationMusicPlayer` (CLA-103). No
/// other app opens: the spike (CLA-102, build 164) showed no Music.app window and no Dock icon.
/// It needs the build signed with the Team ID, and MusicKit access that the user gave.
///
/// MusicKit has no callback for position or track end, so it polls the player every 0.5 s
/// while it has a queue, and reports `.position`, `.trackChanged` and `.trackEnded`.
public final class AppleMusicPlayer: Player {
    /// Runs reported actions. Set it once the `Store` exists.
    public var send: (Action) -> Void = { _ in } {
        didSet { if active, let percent = volume?.read() { send(.volumeReported(percent)) } }  // CLA-168
    }

    private var player: ApplicationMusicPlayer { ApplicationMusicPlayer.shared }
    /// CLA-365 PR B: offline with a known downloaded set (`AppState.downloadedOnly`), the set a
    /// load's queue keeps to, read from the store when the list is read; nil online. The phone
    /// sets it; on the Mac it stays nil.
    public var downloadedNow: () -> DownloadedSet? = { nil }
    /// The generation of the newest load, seek, next or prev. Every report carries it.
    private var generation = 0
    /// Bumped by each load and stop. A load that is not the newest stops at its next step.
    private var loadID = 0
    /// Set by `stop()` and cleared by the next load: nothing may play until then.
    private var stopped = true
    /// A load has not reported yet. The poller then reports nothing, because the old queue's
    /// state with the new generation would end the reducer's pending load too early.
    private var loading = false
    /// The newest play or pause the user asked for. A load applies it when it is ready, so a
    /// pause pressed during a load is kept.
    private var wantsPlay = false
    /// Next (true) and Prev (false) pressed during a load, in order, run once the queue is ready.
    private var pendingSkips: [Bool] = []
    /// The newest seek pressed during a load, run after the skips.
    private var pendingSeek: Double?
    /// The wait before the one more try of a song read that failed (library sync fix B).
    private static let retryWait = 1.0
    private var poller: Timer?
    /// CLA-97: a playback error happened, and no song has played since.
    private var lostControl = false
    /// What the last poll saw, so that only changes are reported.
    private var lastTrack: String?
    private var lastPlaying = false
    /// CLA-323: the load whose queue is in the player now (`setQueue`), nil before the first.
    private var queueSetBy: Int?
    private var shuffle = false
    private var repeatMode = RepeatMode.off
    /// A load set a queue. Before that, nothing here touches MusicKit, so a Spotify user never
    /// starts it.
    private var hasQueue = false
    /// The queued songs by their keys, to the store IDs that the library gave them. The queue's
    /// entries can carry other IDs than the library songs that we queued (build 177: a catalog
    /// ID, not checked on a Mac), so a poll finds the song by any of its keys.
    private var queued = QueueMatch()
    /// CLA-168: the device's output volume (the Mac's, from the app; nil where there is none),
    /// and whether Apple Music is the active service.
    private let volume: (any OutputVolume)?
    private var active = false
    private static let settle = 0.5
    private var quietUntil = Date.distantPast
    private var settling: Task<Void, Never>?
    /// CLA-202: setting `playbackTime` blocks the main actor for a moment, and a scrub seeks on
    /// each wheel step, so a fast turn hung the iPhone (Jason 19:40 JST 12-12). The player jumps
    /// once, to the newest place, when the wheel rests `seekRest` seconds. The bar follows the
    /// wheel at once in the reducer. Polls report no position while a jump waits.
    private static let seekRest = 0.2
    private lazy var seeks = NewestWins<Double>(wait: Self.seekRest) { [weak self] seconds in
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
    private var scrub: (first: ContinuousClock.Instant, last: ContinuousClock.Instant)?
    private var jumped: (target: Double, at: ContinuousClock.Instant, entry: String?)?
    /// CLA-238: setting `playbackTime` held the main actor 1-6 s on far jumps (build 26), so the
    /// owner sets it off the main actor, one set at a time.
    private lazy var seekOwner = SeekOwner(
        set: { seconds in Self.setTime(seconds) },
        allow: { [weak self] seconds in self?.allowSeek(seconds) ?? false },
        done: { [weak self] target, ms, dropped in self?.seekDone(target, ms: ms, dropped: dropped) })
    /// CLA-238: the poll's check after a jump, for a song that the jump lost.
    private var jumpWatch: JumpWatch?
    /// The next set is the one more try after a lost song.
    private var recovering = false
    /// The rebuilt queue plays when the next set lands, if the user wants play. Kept apart from
    /// `recovering`, which a new scrub clears (Codex on #737).
    private var playAfterSet = false
    /// The length of the song that the running set is for, read before the set: a jump that
    /// ends the queue leaves no entry to read it from after (Codex on #737).
    private var seekLength: Double?
    /// Drops a waiting jump (`seeks.cancel()`). CLA-236: the play log says which scrub ended so,
    /// and the check of a jump already sent stops: a new song's time is not its target.
    private func dropSeek(_ why: String) {
        if let target = seeks.value { log.add("scrub end: jump to \(Int(target)) s dropped by \(why)") }
        seeks.cancel()
        seekOwner.drop()  // CLA-238: a set that runs ends as dropped
        scrub = nil
        jumped = nil
        jumpWatch = nil
        recovering = false
        playAfterSet = false
    }
    /// The song that the waiting jump is for: the last song that a poll reported. A song that
    /// ended before the poll saw it has a new entry, so the jump does not match it.
    private var seekTrack: String?
    /// The song in the player now, by our store ID.
    private var nowPlaying: String? {
        guard let entry = player.queue.currentEntry else {
            AppleMusicReads.playing.see(entry: nil, item: nil, track: nil)  // CLA-302: no entry, no song
            return lastTrack
        }
        return storeID(entry) ?? lastTrack
    }

    public init(volume: (any OutputVolume)?) { self.volume = volume }

    /// CLA-230: the iPhone's play log (off on the Mac), and the last entry and status it got.
    private let log = PlayLog.shared
    private var lastLogged = ""
    /// CLA-238: when the poll first saw the queue's current entry.
    private var entryStarted: ContinuousClock.Instant?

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
        log.add("player load \(id) track \(trackID) list \(context.map(ClasifyCore.Playlist.logName) ?? "-") autoplay \(autoplay)" + (at.map { " at \(Int($0)) s" } ?? ""))
        // CLA-243: the player as the new load finds it (error 6 came after a dead queue).
        if hasQueue { log.add("player load \(id) before the new queue: \(playerNow())") }
        Task {
            let started = ContinuousClock.now
            // CLA-202: the list first. A playlist song that is not in the library can carry an ID
            // that neither read by ID knows (seen on the iPhone), but its row in the list is the
            // song itself, with the store ID the library gave it. The read by ID is the fallback.
            var tracks: [Song]?
            if let context { tracks = await AppleMusicReads.songs(for: context) }
            log.add("player load \(id) list read " + (context == nil ? "none" : tracks.map { "\($0.count) songs" } ?? "failed")
                + " in \(PlayLog.ms(since: started)) ms")
            guard id == loadID else { return }
            // CLA-365 PR B: offline with a known downloaded set, the queue (and so its top-ups)
            // holds the downloaded songs and the picked one only.
            let set = downloadedNow()
            if let set, let read = tracks {
                let keep = set.queueRows(read.map { (id: AppleMusicID.song($0.id), catalog: AppleMusicReads.catalogID($0)) }, picked: trackID)
                tracks = keep.map { read[$0] }
                log.add("player load \(id) offline queue: \(keep.count) of \(read.count) songs")
            }
            (whole, offlineSet, offlineWait) = (nil, set, nil)  // CLA-396: set again below with the queue
            let list = tracks?.map { (id: AppleMusicID.song($0.id), keys: Self.keys($0)) } ?? []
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
                        found = try await AppleMusicReads.song(trackID)
                    } catch {
                        // Library sync fix B: one more try after a read that failed, not after "not
                        // found". Only the last error goes to the timeline.
                        try? await Task.sleep(for: .seconds(Self.retryWait))
                        guard id == loadID else { return }
                        found = try await AppleMusicReads.song(trackID)
                    }
                } catch {
                    log.add("player load \(id) read by ID failed: \(Self.describe(error))")
                    // Library sync fix A: a read that failed is not "not found". Its code and domain
                    // go to the timeline, never its message.
                    let error = error as NSError
                    return fail("That song can’t play here", id: id, load: true,
                                note: .musicKitRead(code: error.code, domain: error.domain))
                }
                guard let song = found else { return fail("That song can’t play here", id: id, load: true) }
                guard id == loadID else { return }
                if let tracks, let start = QueueMatch.start(of: trackID, keys: Self.keys(song), in: list) {
                    setQueue(tracks, ids: list.map { $0.id }, from: start.index, load: id)
                    whole = (queueSongs, queueIDs, queueOrder)  // CLA-396
                    queueWhole = Array(queueSongs.indices)
                    queued = QueueMatch(list)
                    log.add("player load \(id) read by ID, queue \(tracks.count) songs from row \(start.index)")
                } else {
                    setQueue([song], ids: [trackID], from: 0, load: id)  // not in the list: plays alone
                    queued = QueueMatch([(id: trackID, keys: Self.keys(song))])
                    log.add("player load \(id) read by ID, queue the one song \(song.title)")
                }
            }
            await start(id, trackID: trackID, at: at)
        }
    }

    /// Prepares and plays the queue that `setQueue` set, for load `id`, then runs what came
    /// during it: a stop, a pause, Next and Prev, a seek. CLA-233: a requeue starts its new
    /// queue here too, at `time`.
    private func start(_ id: Int, trackID: String, at time: Double? = nil, silentSince: ContinuousClock.Instant? = nil) async {
        hasQueue = true  // `setQueue` set Repeat before the queue
        let preparing = ContinuousClock.now
        let song = queueSongs.indices.contains(queueFirst) ? queueSongs[queueFirst] : nil  // CLA-321 (log only)
        // CLA-321 (log only): what ran beside the prepare.
        log.add(AudioLogLines.prepareStart(load: id, readsInFlight: AppleMusicReads.catalogReadsInFlight,
                                           rereadMs: AppleMusicReads.lastReread.map { PlayLog.ms(since: $0) },
                                           network: NetworkPathLog.shared.line, app: AppActiveLog.shared.line,
                                           checkInFlight: checksInFlight > 0))
        do {
            try await player.prepareToPlay()
            log.add("player load \(id) prepareToPlay \(PlayLog.ms(since: preparing)) ms, \(playerNow())")
            if player.queue.currentEntry == nil {  // CLA-326 (log only)
                log.add("player load \(id) no current entry after the prepare: status \(player.state.playbackStatus), "
                    + "entries \(player.queue.entries.count)")
            }
            guard id == loadID else { return }
            if let time {
                let setting = ContinuousClock.now
                player.playbackTime = time
                log.add("player load \(id) place set \(PlayLog.ms(since: setting)) ms")  // CLA-353 (log only)
            }
            if wantsPlay {
                try await player.play()
                #if os(iOS)
                playingHold = StartPlayingHold(load: id, at: clockNow)  // CLA-355
                #endif
            }
            log.add("player load \(id) play() " + (wantsPlay ? "ok" : "not asked") + ", \(playerNow())")
            if let silentSince { log.add("player load \(id) new queue: silent \(PlayLog.ms(since: silentSince)) ms") }
            if let song, log.isOn { log.add("player load \(id) first song kind \(Self.kind(song))") }  // CLA-352 (log only)
            if let song { Task { await self.afterStart(id, song, failed: false) } }  // CLA-321 (log only), after the start
        } catch {
            log.add("player load \(id) failed: \(Self.describe(error))")
            log.add(queueFacts())  // CLA-242
            log.add(Self.startFailed(id, ms: PlayLog.ms(since: preparing), error))  // CLA-321
            if let song { Task { await self.afterStart(id, song, failed: true) } }  // CLA-321 (log only), after the failure
            // A requeue (the own Prev) is no pick: the reducer keeps the song on screen, as after
            // a failed Next (Codex on #736).
            if silentSince != nil, id == loadID { loading = false }
            return fail("That song can’t play here", id: id, load: silentSince == nil, note: .musicKitError((error as NSError).code))
        }
        guard id == loadID else {
            // stop() ran during play(), for example on a service switch: play must not go on.
            // A newer load replaces the queue itself, so stop only when nothing newer started.
            if stopped { player.stop() }
            return
        }
        if !wantsPlay && player.state.playbackStatus == .playing { player.pause() }  // paused during play()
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
            if forward { _ = try? await player.skipToNextEntry() } else { _ = try? await player.skipToPreviousEntry() }
        }
        guard id == loadID else { return }
        if let seek { player.playbackTime = seek }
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
        player.pause()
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
                try await player.play()
                // CLA-344 (log only): no player read while a seek's setter runs (`SeekOwner`).
                log.add(AudioLogLines.playReturned(ms: PlayLog.ms(since: calling),
                                                   status: seekOwner.busy ? "not read (seek)" : "\(player.state.playbackStatus)"))
                checkInterrupted = "play()"  // CLA-325 (log only)
            } catch {
                log.add("player play() failed: \(Self.describe(error))")
                fail("Apple Music can’t play now", id: id, load: false, note: .musicKitError((error as NSError).code))
            }
            if id != loadID && stopped { player.stop() }  // stop() ran during play()
            else if !wantsPlay { player.pause() }  // a pause came during play()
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
        guard hasQueue else { return }
        player.stop()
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
                if forward { try await player.skipToNextEntry() } else { try await player.skipToPreviousEntry() }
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
            log.add("scrub start at \(Int(player.playbackTime)) s of \(Self.length(player.queue.currentEntry)), "
                + "song started \(entryStarted.map { "\(PlayLog.ms(since: $0)) ms" } ?? "-") ago")
        }
        scrub = (first, now)
        seeks.ask(seconds)  // one jump when the wheel rests
    }

    /// CLA-168: MusicKit has no volume control on the Mac (`MPVolumeView` does not work with
    /// `ApplicationMusicPlayer`), so the wheel sets the Mac's own output volume. The reports of
    /// our own writes wait until the wheel rests for `settle` seconds, then the real volume is
    /// reported once: a late echo of an older step must not move the bar back.
    public func setVolume(_ percent: Int) {
        volume?.write(percent)
        quietUntil = Date.now.addingTimeInterval(Self.settle)
        settling?.cancel()
        settling = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.settle))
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
        setModes()
    }

    /// CLA-233: the list that the queue plays, in list order, with the store IDs of its songs;
    /// the row that the queue starts with; and the shape of its order.
    private var queueSongs: [Song] = []
    private var queueIDs: [String] = []
    private var queueFirst = 0
    private var queueShape = QueueOrder.Shape(shuffle: false, repeatMode: .off)
    private var queueSetAt = ContinuousClock.now
    /// CLA-242: the queue's whole order, as rows of `queueSongs`, and how many of its rows are in
    /// the player's queue. The first queue is the picked song alone (`QueueOrder.startWindow`);
    /// CLA-245: `topUp` adds `QueueOrder.topUpStep` more right after it plays, and again each
    /// time the song nears the queue's end.
    private var queueOrder: [Int] = []
    private var queueQueued = 0
    /// CLA-396: the list and order of the last load's queue, which the offline filter starts
    /// from each time; the downloaded set the queue holds now (nil: not filtered); and since
    /// when the filter waits for MusicKit's entries (`QueueOrder.settle`).
    private var whole: (songs: [Song], ids: [String], order: [Int])?
    /// CLA-396: the whole-list row of each row of the queue's list (all rows at a load; the kept
    /// ones after the filter). By row, as a list can hold a song twice (Codex on #1152).
    private var queueWhole: [Int] = []
    private var offlineSet: DownloadedSet?
    private var offlineWait: ContinuousClock.Instant?
    /// CLA-243: an add or a reorder waits for MusicKit to show the entries that we queued
    /// (`QueueOrder.settle`): the load it is for, when the wait started, and the count last
    /// logged. The poll tries again. A newer load or a stop ends it.
    private var addWait: (id: Int, since: ContinuousClock.Instant, seen: Int)?
    private var reorderWait: (id: Int, since: ContinuousClock.Instant, seen: Int)?
    /// CLA-243: when the last add wrote the entries, until the next poll logs how long after it
    /// came: a poll late by seconds means the write held the main thread (build 31: 4 s).
    private var addedAt: ContinuousClock.Instant?
    /// CLA-245: the last top-up and the last skip of the user's own, for the play log.
    private var lastAddAt: ContinuousClock.Instant?
    private var lastSkipAt: ContinuousClock.Instant?

    /// CLA-242: after a failed start, the facts for the play log: the list's size, how many
    /// songs are queued, the time since the queue was set, whether the first song has play
    /// parameters and a catalog ID, and the player's state.
    private func queueFacts() -> String {
        let song = queueSongs.indices.contains(queueFirst) ? queueSongs[queueFirst] : nil
        return "player queue facts: \(queueSongs.count) songs, \(queueQueued) queued, row \(queueFirst), "
            + "\(PlayLog.ms(since: queueSetAt)) ms after the queue, "
            + "play parameters \(song?.playParameters == nil ? "no" : "yes"), "
            + "catalog ID \(song.flatMap(AppleMusicReads.catalogID) == nil ? "no" : "yes"), \(playerNow())"
    }

    /// CLA-321 (log only): a failed start's time and the error's kind: domain, code, the
    /// `userInfo` keys and the underlying error's domain and code. No text: study 2 adds the
    /// kind (`StartFailKind`) from the debug texts, which stay out of the log.
    private static func startFailed(_ id: Int, ms: Int, _ error: any Error) -> String {
        let ns = error as NSError
        let under = ns.userInfo[NSUnderlyingErrorKey] as? NSError
        let kind = StartFailKind.of([under?.userInfo[NSDebugDescriptionErrorKey] as? String,
                                     ns.userInfo[NSDebugDescriptionErrorKey] as? String])
        return AudioLogLines.startFailed(load: id, ms: ms, domain: ns.domain, code: ns.code, keys: ns.userInfo.keys.map { $0 },
                                         underlying: under.map { (domain: $0.domain, code: $0.code) }, kind: kind)
    }

    /// CLA-321 study 2 (log only): the started song's facts once its start ended, and after a
    /// failed start (once per failed load, `checked`) one timed catalog read of the same song, to
    /// see if Apple's servers answer then. Its answer goes to the log line only.
    private var checked = OncePerLoad()
    /// The checks still running, for the next "prepare start" line: a check that runs beside a
    /// new start is no cause of it.
    private var checksInFlight = 0
    private func afterStart(_ id: Int, _ song: Song, failed: Bool) async {
        guard log.isOn else { return }
        // After a good start, the two library reads wait until the song plays, never beside the start.
        if !failed { try? await Task.sleep(for: .seconds(2)) }
        var library = MusicLibraryRequest<Song>()
        library.filter(matching: \.id, equalTo: song.id)
        let inLibrary = (try? await library.response()).map { !$0.items.isEmpty }
        var downloaded: Bool?
        #if os(iOS)
        if inLibrary == true {
            library.includeOnlyDownloadedContent = true
            downloaded = (try? await library.response()).map { !$0.items.isEmpty }
        }
        #endif
        log.add(AudioLogLines.song(load: id, library: inLibrary, downloaded: downloaded))
        guard failed, checked.first(id) else { return }
        // A song not in the library came from the catalog: its ID is the catalog ID.
        let catalogID = inLibrary == false ? song.id.rawValue : AppleMusicReads.catalogID(song)
        let started = ContinuousClock.now
        let outcome: ProbeOutcome
        checksInFlight += 1
        defer { checksInFlight -= 1 }
        if let catalogID {
            do {
                let items = try await MusicCatalogResourceRequest<Song>(matching: \.id, equalTo: MusicItemID(catalogID)).response().items
                outcome = items.isEmpty ? .notFound : .found
            } catch {
                let ns = error as NSError
                outcome = .error(domain: ns.domain, code: ns.code)
            }
        } else {
            outcome = .noCatalogID
        }
        log.add(AudioLogLines.probe(load: id, ms: PlayLog.ms(since: started), outcome: outcome))
    }

    /// CLA-243: the player's status, its entry count and its current entry, for the play log.
    /// CLA-245: and the current entry's index.
    private func playerNow() -> String {
        let queue = player.queue
        return "status \(player.state.playbackStatus), entries \(queue.entries.count), current \(queue.currentEntry?.id ?? "none"), "
            + "index \(currentIndex(queue).map(String.init) ?? "-")"
    }

    /// CLA-245: where the current entry is in the queue's entries.
    private func currentIndex(_ queue: ApplicationMusicPlayer.Queue) -> Int? {
        guard let current = queue.currentEntry else { return nil }
        return queue.entries.firstIndex { $0.id == current.id }.map { queue.entries.distance(from: queue.entries.startIndex, to: $0) }
    }

    private var shape: QueueOrder.Shape { QueueOrder.Shape(shuffle: shuffle, repeatMode: repeatMode) }

    /// CLA-233: queues `songs` (a list, in list order) in our own order (`QueueOrder`), with
    /// row `row` always the first entry: with a big queue, MusicKit played entry 0 (or its own
    /// shuffle) first and applied the start entry seconds later. MusicKit's shuffle stays off.
    /// Repeat is set before the queue. CLA-242: the queue holds only the picked song
    /// (`QueueOrder.split`); `topUp` adds the others in steps of 25 while it plays.
    private func setQueue(_ songs: [Song], ids: [String], from row: Int, load id: Int) {
        var random = SystemRandomNumberGenerator()
        let order = QueueOrder.order(count: songs.count, start: row, shape: shape, using: &random)
        let ordered = QueueOrder.split(order).start.map { songs[$0] }
        guard let first = ordered.first else { return }
        (queueSongs, queueIDs, queueFirst, queueShape) = (songs, ids, row, shape)
        (queueOrder, queueQueued) = (order, ordered.count)
        (addWait, reorderWait, addedAt, lastAddAt) = (nil, nil, nil, nil)
        queueSetAt = .now
        (seenEntries, playingPoll) = (nil, nil)  // CLA-352 (log only)
        addedIDs = [first.id.rawValue]  // CLA-352 (log only)
        queueSetBy = id  // CLA-323: from here on, a failure of this load leaves the old song stopped
        setModes()
        log.add("player load \(id) modes shuffle \(shuffle) (ours) repeat \(repeatMode.rawValue), "
            + "queue \(order.count) from row \(row), start with \(ordered.count)")
        player.queue = ApplicationMusicPlayer.Queue(for: ordered, startingAt: first)
        log.add("player load \(id) queue set: \(playerNow())")  // CLA-243
    }

    /// CLA-245: adds the next `QueueOrder.topUpStep` rows of the order after the queue's last
    /// entry, in place while the song plays (no new queue, no prepareToPlay), when the song is
    /// within `QueueOrder.topUpNear` entries of the end. The poll checks it, and Next checks it
    /// before its skip. Build 32: Next soon after one 740-song add stopped the song.
    /// CLA-243: it writes only when MusicKit shows the entries that we queued
    /// (`QueueOrder.settle`); else the poll tries again, up to `QueueOrder.settleLimitMs`, and
    /// then the queue stays as it is. While one top-up waits, no second one starts: the wait
    /// goes on. Nothing after a newer load or a stop, or when the whole order is in.
    /// CLA-326 (log only): the load whose "no current entry" top-up line is written.
    private var noEntryLogged: Int?
    private func topUp(_ id: Int, why: String) {
        guard id == loadID, !stopped, queueQueued < queueOrder.count else { addWait = nil; return }
        let queue = player.queue
        let before = queue.entries.count
        let waiting = addWait?.id == id
        // The entries that we queued, not the count MusicKit shows: that can lag (CLA-243).
        let index = currentIndex(queue)
        if index == nil, noEntryLogged != id {  // CLA-326 (log only): once per load
            noEntryLogged = id
            log.add("player load \(id) top up (\(why)) with no current entry: entries \(before), "
                + "\(queueQueued) of \(queueOrder.count) queued, " + (queueQueued == 1 ? "the one picked song counts as playing" : "skipped"))
        }
        guard waiting || QueueOrder.needsTopUp(count: queueOrder.count, queued: queueQueued, index: index, entries: queueQueued) else {
            return
        }
        let since = waiting ? addWait?.since ?? .now : .now
        switch QueueOrder.settle(queued: queueQueued, seen: before, waitedMs: PlayLog.ms(since: since)) {
        case .wait:
            // One line when the wait starts and one at each new count, not one at each poll.
            if !waiting || addWait?.seen != before {
                log.add("player load \(id) top up (\(why)) waits: \(queueQueued) queued, MusicKit shows \(before), \(playerNow())")
            }
            addWait = (id, since, before)
            return
        case .giveUp:
            addWait = nil
            queueOrder = Array(queueOrder.prefix(queueQueued))  // no more top-ups for this queue
            return log.add("player load \(id) top up gave up after \(PlayLog.ms(since: since)) ms: "
                + "\(queueQueued) queued, MusicKit shows \(before); the queue ends after \(queueQueued) songs")
        case .write:
            addWait = nil
        }
        let rows = QueueOrder.topUpRows(count: queueOrder.count, queued: queueQueued)
        let playing = queue.currentEntry?.id
        let added = queueOrder[rows].map { queueSongs[$0] }
        let started = ContinuousClock.now
        queue.entries.append(contentsOf: added.map { ApplicationMusicPlayer.Queue.Entry($0) })
        let after = queue.entries.count
        seenEntries = (id, after)  // CLA-352 (log only): our own add is no change to report
        addedIDs.formUnion(added.map(\.id.rawValue))  // CLA-352 (log only)
        (addedAt, lastAddAt) = (.now, .now)
        queueQueued = rows.upperBound
        log.add("player load \(id) top up (\(why)): \(rows.count) songs, entries \(before) -> \(after) in \(PlayLog.ms(since: started)) ms, "
            + "index \(index.map(String.init) ?? "-"), "
            + "current entry \(queue.currentEntry?.id == playing ? "kept" : "changed to \(queue.currentEntry?.id ?? "none")"), "
            + "waited \(PlayLog.ms(since: since)) ms, \(queueQueued) of \(queueOrder.count) queued")
        if log.isOn {  // CLA-352 (log only): the kinds of song that we added, in queue order
            let known = added.filter { AppleMusicReads.catalogID($0) != nil }.count
            log.add("player load \(id) top up kinds: added \(Self.kinds(added)), "
                + "catalog ID known \(known) of \(added.count)")
        }
    }

    /// CLA-233: Shuffle or Repeat changed while a queue plays, so the order's shape changed. The
    /// song that plays now keeps playing: the queue's entries change in place, with no new queue
    /// and no prepareToPlay, so there is no silence. The song becomes the first entry, and the
    /// rest of the list follows in the new order. Nothing when the shape is the same, during a
    /// load (the load checks at its end), after a stop, or after a newer load or stop.
    private func reorder(_ id: Int) async {
        guard id == loadID, hasQueue, !loading, !stopped, shape != queueShape, queueSongs.count > 1,
              let current = nowPlaying, let row = queueIDs.firstIndex(of: current) else {
            reorderWait = nil  // CLA-243: nothing to wait for (a newer load, a stop, or the shape is back)
            return
        }
        let queue = player.queue
        // CLA-243: write only when MusicKit shows the entries that we queued; else the poll tries again.
        let seen = queue.entries.count
        let since = reorderWait?.id == id ? reorderWait?.since ?? .now : .now
        switch QueueOrder.settle(queued: queueQueued, seen: seen, waitedMs: PlayLog.ms(since: since)) {
        case .wait:
            if reorderWait?.id != id || reorderWait?.seen != seen {
                log.add("player reorder waits: \(queueQueued) queued, MusicKit shows \(seen), \(playerNow())")
            }
            reorderWait = (id, since, seen)
            return
        case .giveUp:
            reorderWait = nil  // no more tries; the next pick uses the new shape
            return log.add("player reorder gave up after \(PlayLog.ms(since: since)) ms: \(queueQueued) queued, MusicKit shows \(seen)")
        case .write:
            reorderWait = nil
        }
        guard let playing = queue.currentEntry, let index = queue.entries.firstIndex(where: { $0.id == playing.id }) else {
            return log.add("player reorder skipped: no current entry")  // the next pick uses the new shape
        }
        var random = SystemRandomNumberGenerator()
        let order = QueueOrder.order(count: queueSongs.count, start: row, shape: shape, using: &random)
        // CLA-245: the song, then the next step of the new order; `topUp` adds the rest near the end.
        let next = QueueOrder.topUpRows(count: order.count, queued: 1)
        let entries = order[next].map { ApplicationMusicPlayer.Queue.Entry(queueSongs[$0]) }
        addedIDs.formUnion(order[next].map { queueSongs[$0].id.rawValue })  // CLA-352 (log only)
        queue.entries.replaceSubrange(queue.entries.index(after: index)..<queue.entries.endIndex, with: entries)
        queue.entries.removeSubrange(queue.entries.startIndex..<index)
        (queueFirst, queueShape) = (row, shape)
        (queueOrder, queueQueued, addWait) = (order, next.upperBound, nil)  // a top-up that waited is for the old order
        syncWhole()  // CLA-396 (Codex on #1152)
        seenEntries = (id, queue.entries.count)  // CLA-352 (log only): our own change
        log.add("player reorder in place: shuffle \(shuffle) repeat \(repeatMode.rawValue), \(queue.entries.count) entries, "
            + "\(queueQueued) of \(queueOrder.count) queued, "
            + "current entry \(queue.currentEntry?.id == playing.id ? "kept" : "changed to \(queue.currentEntry?.id ?? "none")")")
    }

    /// CLA-396: offline with a known downloaded set (Offline Mode, or no network), a queue that
    /// started online, or before the set came or changed, keeps only the downloaded songs of the
    /// same list. In place, as `reorder`: the playing entry stays (never removed or started
    /// again), the entries after it become the downloaded songs in the same order
    /// (`DownloadedSet.offlineQueue`, from the load's whole list), and the earlier ones go. Top-ups
    /// and the own Prev then use the kept songs. Back online nothing changes until the next pick.
    private func offlineFilter(_ id: Int) {
        guard id == loadID, hasQueue, !loading, !stopped, let set = downloadedNow(), set != offlineSet, let whole,
              nowPlaying != nil else { return }
        let queue = player.queue
        let since = offlineWait ?? .now
        switch QueueOrder.settle(queued: queueQueued, seen: queue.entries.count, waitedMs: PlayLog.ms(since: since)) {
        case .wait:
            if offlineWait == nil { log.add("player offline queue waits: \(queueQueued) queued, MusicKit shows \(queue.entries.count)") }
            offlineWait = since
            return
        case .giveUp:
            (offlineSet, offlineWait) = (set, nil)  // no more tries for this set; a failure still skips
            return log.add("player offline queue gave up after \(PlayLog.ms(since: since)) ms")
        case .write:
            offlineWait = nil
        }
        guard let entry = queue.currentEntry, let index = queue.entries.firstIndex(where: { $0.id == entry.id }) else {
            return log.add("player offline queue skipped: no current entry")  // the next poll tries again
        }
        // The entries are the order's first `queueQueued` rows (settled above), so the playing
        // occurrence is the order's row at the entry's place (Codex on #1152: a song twice).
        guard queueOrder.indices.contains(index), queueWhole.indices.contains(queueOrder[index]) else {
            return log.add("player offline queue skipped: entry \(index + 1) not in the order")
        }
        let playing = queueWhole[queueOrder[index]]
        let rows = whole.songs.map { (id: AppleMusicID.song($0.id), catalog: AppleMusicReads.catalogID($0)) }
        let kept = set.offlineQueue(rows, order: whole.order, playing: playing, repeatAll: repeatMode == .all)
        let songs = kept.rows.map { whole.songs[$0] }, ids = kept.rows.map { whole.ids[$0] }
        let next = QueueOrder.topUpRows(count: kept.order.count, queued: 1)
        let entries = kept.order[next].map { ApplicationMusicPlayer.Queue.Entry(songs[$0]) }
        addedIDs.formUnion(kept.order[next].map { songs[$0].id.rawValue })  // CLA-352 (log only)
        queue.entries.replaceSubrange(queue.entries.index(after: index)..<queue.entries.endIndex, with: entries)
        queue.entries.removeSubrange(queue.entries.startIndex..<index)
        (queueSongs, queueIDs, queueFirst) = (songs, ids, kept.first)
        (queueOrder, queueQueued, addWait) = (kept.order, next.upperBound, nil)
        (queueWhole, offlineSet) = (kept.rows, set)
        seenEntries = (id, queue.entries.count)  // CLA-352 (log only): our own change
        log.add("player offline queue in place: \(kept.rows.count) of \(whole.songs.count) rows kept, "
            + "\(queue.entries.count) entries, \(queueQueued) of \(queueOrder.count) queued, "
            + "current entry \(queue.currentEntry?.id == entry.id ? "kept" : "changed")")
    }

    /// CLA-396 (Codex on #1152): a reorder (Shuffle or Repeat changed) or a requeue gave the queue a
    /// new order: the whole list's order follows, so the offline filter keeps it. While the queue
    /// is filtered, its order is over the kept songs: the whole list's order is that, by their rows
    /// in the whole list (the songs left out stay out, as they were not downloaded).
    private func syncWhole() {
        guard let whole else { return }
        self.whole?.order = DownloadedSet.wholeOrder(queueOrder, rows: queueWhole, previous: whole.order)
    }

    /// CLA-396: while the offline filter is on, a song that cannot play goes on to the next
    /// entry (a downloaded song) when there is one. False when there is none, or online: the
    /// caller then fails or ends as before.
    private func offlineSkip() -> Bool {
        guard downloadedNow() != nil, offlineSet != nil, hasQueue, !stopped, let index = currentIndex(player.queue) else { return false }
        func step() -> QueueOrder.OfflineSkip {
            QueueOrder.offlineSkip(index: index, entries: player.queue.entries.count, queued: queueQueued, count: queueOrder.count)
        }
        if step() == .topUpFirst { topUp(loadID, why: "offline skip") }  // #1286: the rows not queued yet
        guard step() == .next else { return false }
        log.add("player offline skip: entry \(index + 1) of \(player.queue.entries.count) could not play, next entry")
        lastPlaying = false
        let id = loadID
        Task {
            var skipped = false
            do {
                try await player.skipToNextEntry()
                skipped = true
                guard id == loadID, !stopped, wantsPlay else { return }
                try await player.play()
                // As in `playAfterRecovery`: a stop or a pause that came during `play()` wins (Codex on #1152).
                if id != loadID && stopped { player.stop() } else if !wantsPlay { player.pause() }
            } catch {
                // CTO + Codex on #1152: never stranded. A song that would not play goes on to the
                // next entry; with none left (or a skip that failed) it ends as built: `.trackEnded`,
                // so the store pauses and says "You’re offline right now".
                log.add("player offline skip failed: \(Self.describe(error))")
                guard id == loadID, !stopped else { return }
                if skipped && offlineSkip() { return }
                send(.trackEnded(generation: generation))
            }
        }
        return true
    }

    /// The row to queue again from for a Prev that MusicKit's own Prev gets wrong: CLA-233, Prev
    /// on the queue's first song goes up the list (`QueueOrder.prevRow`); CLA-245, Repeat All on
    /// the queue's first entry while only part of the order is queued wraps to the order's end,
    /// not to the last queued entry (`QueueOrder.wrapRow`, Codex on #745). Nil: MusicKit's Prev.
    private func ownPrevRow() -> Int? {
        if let current = nowPlaying, let playing = queueIDs.firstIndex(of: current),
           let row = QueueOrder.prevRow(playing: playing, first: queueFirst, shape: queueShape) {
            return row
        }
        return QueueOrder.wrapRow(order: queueOrder, queued: queueQueued, index: currentIndex(player.queue),
                                  repeatAll: repeatMode == .all)
    }

    /// CLA-233: a new queue of the same list from row `row`, at `time` (nil: the song's start),
    /// for the own Prev on the queue's first song (`QueueOrder.prevRow`), run as a load of that song, so Pause, Stop, Next, Prev and a seek during it wait for it
    /// (Codex on #736). Its play log line says how long the music was silent.
    private func requeue(_ id: Int, from row: Int, at time: Double?, why: String, then skips: [Bool] = [], seek: Double? = nil) async {
        guard id == loadID, hasQueue, !stopped, queueIDs.indices.contains(row) else { return }
        let silent = ContinuousClock.now
        loadID += 1
        let mine = loadID
        loading = true
        dropSeek("a " + why)
        pendingSkips = skips  // the skips and the seek that came after a pending Prev
        pendingSeek = seek
        log.add("player load \(mine) \(why): from row \(row) at \(Int(time ?? 0)) s")
        setQueue(queueSongs, ids: queueIDs, from: row, load: mine)
        syncWhole()  // CLA-396 (Codex on #1152)
        await start(mine, trackID: queueIDs[row], at: time, silentSince: silent)
    }

    private func setModes() {
        player.state.shuffleMode = .off  // CLA-233: our own order (`QueueOrder`)
        player.state.repeatMode = switch repeatMode {
        case .off: MusicKit.MusicPlayer.RepeatMode.none
        case .one: .one
        case .all: .all
        }
    }

    /// Reports with the newest generation: a Next or Prev during the load moved it on.
    /// CLA-203: `note` is MusicKit's error, for the problem timeline: only its number (and,
    /// for a failed song read, its domain); nil when the song was not found (no error).
    private func fail(_ message: String, id: Int, load: Bool, note: EngineNote? = nil) {
        log.add("player fail \(id)\(id == loadID ? "" : " (old load)"): \(message)")
        guard id == loadID else { return }
        if !load && offlineSkip() { return }  // CLA-396: offline, the next downloaded song plays instead
        if let note { send(.note(note)) }
        // CLA-323: a load that set its queue before it failed replaced the old one: nothing plays.
        let oldStopped = load && LoadFailure.oldSongStopped(queueSetBy: queueSetBy, failed: id)
        if load {  // else the old queue, if any, plays on and reports again
            loading = false
            if oldStopped { dropDeadQueue(id) } else if hasQueue && !wantsPlay { player.pause() }  // the user paused during the load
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
        player.stop()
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
        poller = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
    }

    private func poll() {
        guard !stopped else { return }  // stop() also ends the timer; this is a second guard
        guard !loading else { return held("loading") }
        guard !seekOwner.busy else { return held("seek") }  // CLA-238: reads wait for the set; the bar keeps the wheel's place
        if let heldSince {  // CLA-318 (log only): polls were skipped for more than 2 s
            if PlayLog.ms(since: heldSince.at) > 2000 { log.add("poll was held \(PlayLog.ms(since: heldSince.at)) ms (\(heldSince.why))") }
            self.heldSince = nil
        }
        let status = player.state.playbackStatus
        let playing = status == .playing
        logInterrupted(status)  // CLA-325 (log only)
        watchMove(status)  // CLA-344 (log only)
        logEntries(status)  // CLA-352 (log only)
        if let watch = jumpWatch {  // CLA-238: before the queue's end, which a lost song also looks like
            let entry = player.queue.currentEntry
            let verdict = watch.check(lost: entry == nil || status == .stopped, now: entry.flatMap(storeID),
                                      time: player.playbackTime, ms: PlayLog.ms(since: watch.at))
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
                    + ", kinds \(kept(player.queue.entries))")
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
        if playing && seeks.value == nil { send(.position(player.playbackTime, generation: generation)) }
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

    /// CLA-230: one play log line for each change of the queue's entry or of the status, not
    /// one for each poll: the entry, its title, our store ID for it, the status and the time.
    private func logChange(_ status: MusicKit.MusicPlayer.PlaybackStatus) {
        guard log.isOn else { return }
        let entry = player.queue.currentEntry
        let seen = "\(entry?.id ?? "none") \(status)"
        guard seen != lastLogged else { return }
        if entry?.id != lastLogged.split(separator: " ").first.map(String.init) { entryStarted = .now }  // CLA-238
        lastLogged = seen
        if status == .playing { AppleMusicReads.lastPlayingAt = .now }  // repeat work (log only)
        log.add("poll entry \(entry?.id ?? "none") \(entry?.title ?? "-") as \(entry.flatMap(storeID) ?? "not ours"), "
            + "status \(status), \(Int(player.playbackTime)) s")
    }

    /// CLA-344 (log only): at a Play, the player's state and what ran beside it, then a watch for
    /// the first move of the song's time (`PlayMoveWatch`). Only reads; a pause, a new load or a
    /// stop ends the watch with no line.
    private var moveWatch: PlayMoveWatch?
    private let clockStart = ContinuousClock.now
    private var clockNow: Double { Double(PlayLog.ms(since: clockStart)) / 1000 }

    private func logResume(_ id: Int) {
        guard log.isOn else { return }
        // A read waits for a running seek's setter (`SeekOwner`, 1-6 s): no line, no watch then.
        guard !seekOwner.busy else { return log.add("player play: state not read, a seek runs") }
        let ended = InterruptionLog.shared.lastEnded
        log.add(AudioLogLines.resume(prepared: player.isPreparedToPlay, status: "\(player.state.playbackStatus)",
                                     interruptionEndedMs: ended.map { PlayLog.ms(since: $0.at) }, shouldResume: ended?.shouldResume,
                                     readsInFlight: AppleMusicReads.catalogReadsInFlight, network: NetworkPathLog.shared.line))
        moveWatch = PlayMoveWatch(load: id, time: player.playbackTime, at: clockNow)
    }

    private func watchMove(_ status: MusicKit.MusicPlayer.PlaybackStatus) {
        guard let watch = moveWatch else { return }
        guard watch.holds(load: loadID, wantsPlay: wantsPlay, stopped: stopped) else { moveWatch = nil; return }
        guard let verdict = watch.check(time: player.playbackTime, at: clockNow) else { return }
        log.add(AudioLogLines.playMove(verdict, status: "\(status)"))
        moveWatch = nil
    }

    /// CLA-352 (log only): the entry count that the last poll saw, or our own last change to the
    /// queue, for this load; and the last poll that saw the player playing (its time in the song).
    private var seenEntries: (id: Int, count: Int)?
    private var playingPoll: (at: ContinuousClock.Instant, time: Double)?
    /// CLA-352 (log only): the IDs of the songs that this queue got from us, in memory only and
    /// never logged, to count kept entries whose song came back under another ID.
    private var addedIDs: Set<String> = []

    /// The kinds of the entries MusicKit holds, and how many carry an ID that we added.
    private func kept(_ entries: some Collection<ApplicationMusicPlayer.Queue.Entry>) -> String {
        let ids = entries.map { entry -> String? in
            if case .song(let song) = entry.item { return song.id.rawValue }
            return nil
        }
        return Self.kinds(entries) + ", " + QueueKinds.ours(ids, added: addedIDs) + ", " + matched(entries)
    }

    /// CLA-352 (log only): how many entries match a song of this load's list by its keys, the
    /// same match as `storeID` but with no side effect (no `AppleMusicReads.playing` change).
    private func matched(_ entries: some Collection<ApplicationMusicPlayer.Queue.Entry>) -> String {
        let count = entries.filter { entry in
            if case .song(let song) = entry.item, queued.id(for: Self.keys(song)) != nil { return true }
            return entry.subtitle.flatMap { queued.id(title: entry.title, artist: $0) } != nil
        }.count
        return QueueKinds.matched(count, of: entries.count)
    }

    /// CLA-352 (log only): a line when MusicKit's entry count changes with no add of ours, with
    /// the kinds of song that it kept (`QueueKinds`). Only reads.
    private func logEntries(_ status: MusicKit.MusicPlayer.PlaybackStatus) {
        guard log.isOn, hasQueue else { return }
        if status == .playing { playingPoll = (.now, player.playbackTime) }
        let entries = player.queue.entries
        guard let seen = seenEntries, seen.id == loadID else { seenEntries = (loadID, entries.count); return }
        guard entries.count != seen.count else { return }
        seenEntries = (loadID, entries.count)
        log.add("poll entries \(seen.count) -> \(entries.count) with no change of ours: status \(status), "
            + "\(Int(player.playbackTime)) s, kinds \(kept(entries))")
    }

    private static func kinds(_ entries: some Sequence<ApplicationMusicPlayer.Queue.Entry>) -> String {
        QueueKinds.line(entries.map { entry in
            guard case .song(let song) = entry.item else { return QueueKinds.kind(nil) }
            return kind(song)
        })
    }

    private static func kinds(_ songs: [Song]) -> String { QueueKinds.line(songs.map(kind)) }

    private static func kind(_ song: Song) -> Character {
        QueueKinds.kind(song.id.rawValue, playlistOnly: AppleMusicReads.playlistOnly.contains(song.id))
    }

    /// CLA-325 (log only): a call that returned with no error, for the next poll to check.
    private var checkInterrupted: String?
    private var wasInterrupted = false

    /// CLA-325 (log only): one line when the status goes to or leaves `.interrupted`, with the
    /// audio session's facts, and one when a `play()` or skip returned ok but the status is
    /// still `.interrupted` at the next poll. Never a line per poll.
    private func logInterrupted(_ status: MusicKit.MusicPlayer.PlaybackStatus) {
        let call = checkInterrupted
        checkInterrupted = nil
        let now = status == .interrupted
        let changed = now != wasInterrupted
        wasInterrupted = now
        guard log.isOn, changed || (now && call != nil) else { return }
        #if os(iOS)
        let facts = AudioSessionLog.facts()
        #else
        let facts = "no session facts"
        #endif
        if changed {
            log.add(AudioLogLines.interrupted(now, status: "\(status)", session: facts))
        } else if let call {
            log.add(AudioLogLines.stillInterrupted(after: call, session: facts))
        }
    }

    /// CLA-255: one play log line with the audio quality that MusicKit reports, at each new
    /// entry and each change of the line, not at each poll.
    private func logQuality() {
        guard log.isOn else { return }
        let entry = player.queue.currentEntry
        var offers: [String]?
        if case .song(let song) = entry?.item { offers = song.audioVariants?.map { String(describing: $0) } }
        var line = QualityLine(now: player.state.audioVariant.map { String(describing: $0) }, offers: offers)
        #if os(iOS)
        // The port's type only, never its name (a name can hold the owner's name).
        if let output = AVAudioSession.sharedInstance().currentRoute.outputs.first {
            line.port = output.portType.rawValue
            line.spatial = output.isSpatialAudioEnabled
            line.channels = output.channels?.count
        }
        #endif
        guard entry?.id != lastQualityEntry || line != lastQuality else { return }
        lastQualityEntry = entry?.id
        lastQuality = line
        log.add(line.text)
    }
    private var lastQualityEntry: String?
    private var lastQuality: QualityLine?

    #if os(iOS)
    /// CLA-272: reports the quality mark of the playing song (`.audioBadge`) when it or the song
    /// changes, not at each poll. MusicKit's quality, mapped by its case to the four marks.
    private func reportBadge(_ track: String) {
        let report = AudioBadgeReport(Self.badge(player.state.audioVariant), track: track)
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

    /// CLA-236: the jump at the scrub's end, with play log lines: the target and how long after
    /// the scrub's last and first steps, and how long setting `playbackTime` held the main actor.
    private func jump(to seconds: Double) {
        if let scrub {
            log.add("scrub end: jump to \(Int(seconds)) s, \(PlayLog.ms(since: scrub.last)) ms after the last step, "
                + "\(PlayLog.ms(since: scrub.first)) ms after the first")
        }
        scrub = nil
        if seekOwner.busy { log.add("seek to \(Int(seconds)) s waits for the set that runs") }
        seekOwner.send(seconds)
    }

    /// CLA-238: sets the time. It runs off the main actor (`SeekOwner`): it can take seconds.
    private nonisolated static func setTime(_ seconds: Double) {
        ApplicationMusicPlayer.shared.playbackTime = seconds
    }

    /// CLA-238: no set while the player has no entry, or plays another song than the jump's.
    /// It runs on the main actor with no set running, so its reads do not wait.
    private func allowSeek(_ seconds: Double) -> Bool {
        let entry = player.queue.currentEntry
        guard entry != nil, entry.flatMap(storeID) ?? lastTrack == seekTrack else {
            log.add("seek to \(Int(seconds)) s dropped: " + (entry == nil ? "the player has no song" : "another song"))
            if entry == nil, !recovering, let watch = jumpWatch {  // the newest place is the one to rebuild at (Codex on #737)
                jumpWatch = JumpWatch(target: seconds, track: watch.track, length: watch.length, retried: watch.retried, at: watch.at)
                return false
            }
            if recovering {  // the new queue has no song either: playback failed
                recovering = false
                lastPlaying = false
                fail("That song can’t play here", id: loadID, load: false)
            }
            return false
        }
        // CLA-238: a line before the set, so a hang inside it still shows its target.
        log.add("seek setting playbackTime to \(Int(seconds)) s of \(Self.length(entry)), off the main actor")
        seekLength = Self.seconds(entry)
        return true
    }

    /// CLA-238: a set ended. A dropped one (a load, a stop or a skip came) is not checked.
    private func seekDone(_ seconds: Double, ms: Int, dropped: Bool) {
        guard !dropped else { return log.add("seek to \(Int(seconds)) s set in \(ms) ms, after a load, stop or skip: not checked") }
        let entry = player.queue.currentEntry
        log.add("seek sent: playbackTime set in \(ms) ms, reads \(Int(player.playbackTime)) s")
        jumped = log.isOn ? (seconds, ContinuousClock.now, entry?.id) : nil
        jumpWatch = JumpWatch(target: seconds, track: seekTrack, length: seekLength ?? Self.seconds(entry), retried: recovering)
        if playAfterSet {  // the new queue plays from the target, not from 0:00
            playAfterSet = false
            playAfterRecovery(loadID)
        }
        recovering = false
    }

    /// CLA-238: plays the rebuilt queue if the user wants play. A pause or stop that comes
    /// during `play()` is applied after it, as in `resume()` (Codex on #737).
    private func playAfterRecovery(_ id: Int) {
        Task {
            guard id == loadID, !stopped, wantsPlay else { return }
            do { try await player.play() } catch {
                log.add("seek recovery play() failed: \(Self.describe(error))")
                // As in `resume()`: the user sees the failure, not a song that seems to play (Codex on #737).
                return fail("Apple Music can’t play now", id: id, load: false, note: .musicKitError((error as NSError).code))
            }
            if id != loadID && stopped { player.stop() }  // stop() ran during play()
            else if !wantsPlay { player.pause() }  // a pause came during play()
        }
    }

    /// CLA-238: a jump lost the song (no entry, paused or stopped). Builds the queue again at that
    /// song, as a load does, and jumps once more. A second loss is a playback failure.
    private func recover(_ watch: JumpWatch) {
        jumpWatch = nil
        guard let track = watch.track, let row = queueIDs.firstIndex(of: track) else {
            log.add("seek lost the song at \(Int(watch.target)) s, and it is not in our queue: playback failed")
            lastPlaying = false
            return fail("That song can’t play here", id: loadID, load: false)
        }
        log.add("seek lost the song at \(Int(watch.target)) s: queue built again at \(track), jump again")
        // A scrub that still waits for the wheel to rest goes to the rebuilt queue (Codex on #737).
        if let waiting = seeks.value { pendingSeek = waiting }
        seeks.cancel()
        scrub = nil
        loadID += 1
        loading = true
        lastPlaying = false
        let id = loadID
        Task {
            setQueue(queueSongs, ids: queueIDs, from: row, load: id)  // CLA-233: the same list, from the song's row
            syncWhole()  // CLA-396 (Codex on #1152)
            do {
                try await player.prepareToPlay()
            } catch {
                guard id == loadID else { return }
                log.add("seek recovery failed: \(Self.describe(error))")
                loading = false
                return fail("That song can’t play here", id: id, load: false, note: .musicKitError((error as NSError).code))
            }
            guard id == loadID else { return }
            loading = false
            topUp(id, why: "recover")  // CLA-245
            // Next, Prev and a seek pressed while the queue was built run now, as after a load.
            let skips = pendingSkips, seek = pendingSeek
            pendingSkips = []
            pendingSeek = nil
            guard skips.isEmpty else {
                lastTrack = nil  // the next poll reports the song that the skips reached
                for (i, forward) in skips.enumerated() {
                    // CLA-233: a Prev on the queue's first song goes up the list, as in `start`.
                    if !forward, let prev = ownPrevRow() {
                        return await requeue(id, from: prev, at: nil, why: "prev", then: Array(skips[(i + 1)...]), seek: seek)
                    }
                    if forward { topUp(id, why: "next") }  // CLA-245 (Codex on #745)
                    if forward { _ = try? await player.skipToNextEntry() } else { _ = try? await player.skipToPreviousEntry() }
                }
                guard id == loadID else { return }
                guard let seek else { return playAfterRecovery(id) }
                // A seek after the skips is for the song that they reached (Codex on #737).
                seekTrack = player.queue.currentEntry.flatMap(storeID)
                recovering = true
                playAfterSet = true
                return seekOwner.send(seek)  // `seekDone` plays when it lands
            }
            lastTrack = track
            seekTrack = track
            recovering = true
            playAfterSet = true
            seekOwner.send(seek ?? watch.target)  // `seekDone` plays when it lands
        }
    }

    /// CLA-236: one line when a poll first finds the song within 1 s of the jump's target, or
    /// that it was not there after 10 s.
    private func logJump() {
        guard let jumped else { return }
        guard player.queue.currentEntry?.id == jumped.entry else {
            log.add("seek to \(Int(jumped.target)) s not checked: another song")
            self.jumped = nil
            return
        }
        let at = player.playbackTime, ms = PlayLog.ms(since: jumped.at)
        if abs(at - jumped.target) < 1 {
            log.add("seek reached \(Int(jumped.target)) s, \(ms) ms after it was sent")
        } else if ms > 10_000 {
            log.add("seek not at \(Int(jumped.target)) s after 10 s: at \(Int(at)) s")
        } else {
            return
        }
        self.jumped = nil
    }

    /// CLA-238: a queue entry's length for the play log, "N s long" or "unknown length".
    private static func length(_ entry: ApplicationMusicPlayer.Queue.Entry?) -> String {
        seconds(entry).map { "\(Int($0)) s long" } ?? "unknown length"
    }

    /// CLA-238: a queue entry's length in seconds, when it has one.
    private static func seconds(_ entry: ApplicationMusicPlayer.Queue.Entry?) -> Double? {
        guard case .song(let song) = entry?.item else { return nil }
        return song.duration
    }

    /// CLA-230: an error for the play log: its domain, code and text. MusicKit's texts hold no
    /// token or email.
    private static func describe(_ error: any Error) -> String {
        let e = error as NSError
        return "\(e.domain) \(e.code) \(e.localizedDescription)"
    }

    /// The store ID of the song that a queue entry plays, or nil if it is not one that we queued.
    /// CLA-302: it keeps the entry's song with that store ID for the library add
    /// (`AppleMusicReads.playing`); an entry with no song or no match clears it.
    private func storeID(_ entry: ApplicationMusicPlayer.Queue.Entry) -> String? {
        if case .song(let song) = entry.item, let id = queued.id(for: Self.keys(song)) {
            AppleMusicReads.playing.see(entry: entry.id, item: song, track: id)
            return id
        }
        AppleMusicReads.playing.see(entry: entry.id, item: nil, track: nil)
        // Not resolved yet, or no known key: the title and artist that the entry shows.
        return entry.subtitle.flatMap { queued.id(title: entry.title, artist: $0) }
    }

    /// The keys that can name one song: its MusicKit ID, its catalog ID, its ISRC, and last its
    /// title with its artist.
    private static func keys(_ song: Song) -> SongKeys {
        SongKeys(
            ids: [song.id.rawValue] + (AppleMusicReads.catalogID(song).map { [$0] } ?? []),
            isrc: song.isrc, title: song.title, artist: song.artistName)
    }
}
