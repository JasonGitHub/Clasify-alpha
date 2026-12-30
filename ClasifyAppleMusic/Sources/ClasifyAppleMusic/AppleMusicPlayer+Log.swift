import ClasifyCore
import Foundation
#if os(iOS)
import AVFoundation  // CLA-255: the audio route for the quality line. Its AudioToolbox has a C type
// `MusicPlayer` too, so this file names MusicKit's as `MusicKit.MusicPlayer`.
#endif
@preconcurrency import MusicKit  // as in `AppleMusicPlayer.swift`

/// `EnginePlayer`, the play log's lines (`PlayLog`). They only read the player and never change
/// what plays. The state is in the class (`AppleMusicPlayer.swift`).
extension EnginePlayer {
    /// CLA-242: after a failed start, the facts for the play log: the list's size, how many
    /// songs are queued, the time since the queue was set, whether the first song has play
    /// parameters and a catalog ID, and the player's state.
    func queueFacts() -> String {
        let song = queueSongs.indices.contains(queueFirst) ? queueSongs[queueFirst] : nil
        return "player queue facts: \(queueSongs.count) songs, \(queueQueued) queued, row \(queueFirst), "
            + "\(PlayLog.ms(since: queueSetAt)) ms after the queue, "
            + "play parameters \(song.map(engine.hasPlayParameters) == true ? "yes" : "no"), "
            + "catalog ID \(song.flatMap(engine.catalogID) == nil ? "no" : "yes"), \(playerNow())"
    }

    /// CLA-321 (log only): a failed start's time and the error's kind: domain, code, the
    /// `userInfo` keys and the underlying error's domain and code. No text: study 2 adds the
    /// kind (`StartFailKind`) from the debug texts, which stay out of the log.
    static func startFailed(_ id: Int, ms: Int, _ error: any Error) -> String {
        let ns = error as NSError
        let under = ns.userInfo[NSUnderlyingErrorKey] as? NSError
        let kind = StartFailKind.of([under?.userInfo[NSDebugDescriptionErrorKey] as? String,
                                     ns.userInfo[NSDebugDescriptionErrorKey] as? String])
        return AudioLogLines.startFailed(load: id, ms: ms, domain: ns.domain, code: ns.code, keys: ns.userInfo.keys.map { $0 },
                                         underlying: under.map { (domain: $0.domain, code: $0.code) }, kind: kind)
    }

    /// CLA-243: the player's status, its entry count and its current entry, for the play log.
    /// CLA-245: and the current entry's index.
    func playerNow() -> String {
        return "status \(engine.status), entries \(engine.entries.count), current \(log.entry(engine.currentEntry.map(engine.entryID))), "
            + "index \(currentIndex().map(String.init) ?? "-")"
    }

    /// CLA-230: one play log line for each change of the queue's entry or of the status, not
    /// one for each poll: the entry, its title’s length, our number for its song, the status and the time.
    func logChange(_ status: MusicKit.MusicPlayer.PlaybackStatus) {
        guard log.isOn else { return }
        let entry = engine.currentEntry
        let seen = "\(entry.map(engine.entryID) ?? "none") \(status)"
        guard seen != lastLogged else { return }
        if entry.map(engine.entryID) != lastLogged.split(separator: " ").first.map(String.init) { entryStarted = .now }  // CLA-238
        lastLogged = seen
        if status == .playing { AppleMusicReads.lastPlayingAt = .now }  // repeat work (log only)
        log.add("poll entry \(log.entry(entry.map(engine.entryID))) \(PlayLog.title(entry.map(engine.entryTitle))) as \(entry.flatMap(storeID).map(log.song) ?? "not ours"), "
            + "status \(status), \(Int(engine.playbackTime)) s")
    }

    func logResume(_ id: Int) {
        guard log.isOn else { return }
        // A read waits for a running seek's setter (`SeekOwner`, 1-6 s): no line, no watch then.
        guard !seekOwner.busy else { return log.add("player play: state not read, a seek runs") }
        let ended = InterruptionLog.shared.lastEnded
        log.add(AudioLogLines.resume(prepared: engine.isPreparedToPlay, status: "\(engine.status)",
                                     interruptionEndedMs: ended.map { PlayLog.ms(since: $0.at) }, shouldResume: ended?.shouldResume,
                                     readsInFlight: AppleMusicReads.catalogReadsInFlight, network: NetworkPathLog.shared.line))
        moveWatch = PlayMoveWatch(load: id, time: engine.playbackTime, at: clockNow)
    }

    func watchMove(_ status: MusicKit.MusicPlayer.PlaybackStatus) {
        guard let watch = moveWatch else { return }
        guard watch.holds(load: loadID, wantsPlay: wantsPlay, stopped: stopped) else { moveWatch = nil; return }
        guard let verdict = watch.check(time: engine.playbackTime, at: clockNow) else { return }
        log.add(AudioLogLines.playMove(verdict, status: "\(status)"))
        moveWatch = nil
    }

    /// The kinds of the entries MusicKit holds, and how many carry an ID that we added.
    func kept(_ entries: some Collection<Entry>) -> String {
        let ids = entries.map { entry -> String? in
            if let song = engine.songOf(entry) { return engine.songID(song) }
            return nil
        }
        return kinds(entries) + ", " + QueueKinds.ours(ids, added: addedIDs) + ", " + matched(entries)
    }

    /// CLA-352 (log only): how many entries match a song of this load's list by its keys, the
    /// same match as `storeID` but with no side effect (no `AppleMusicReads.playing` change).
    private func matched(_ entries: some Collection<Entry>) -> String {
        let count = entries.filter { entry in
            if let song = engine.songOf(entry), queued.id(for: engine.keys(song)) != nil { return true }
            return engine.subtitle(entry).flatMap { queued.id(title: engine.entryTitle(entry), artist: $0) } != nil
        }.count
        return QueueKinds.matched(count, of: entries.count)
    }

    /// CLA-352 (log only): a line when MusicKit's entry count changes with no add of ours, with
    /// the kinds of song that it kept (`QueueKinds`). Only reads.
    func logEntries(_ status: MusicKit.MusicPlayer.PlaybackStatus) {
        guard log.isOn, hasQueue else { return }
        if status == .playing { playingPoll = (.now, engine.playbackTime) }
        let entries = engine.entries
        guard let seen = seenEntries, seen.id == loadID else { seenEntries = (loadID, entries.count); return }
        guard entries.count != seen.count else { return }
        seenEntries = (loadID, entries.count)
        log.add("poll entries \(seen.count) -> \(entries.count) with no change of ours: status \(status), "
            + "\(Int(engine.playbackTime)) s, kinds \(kept(entries))")
    }

    func kinds(_ entries: some Sequence<Entry>) -> String {
        QueueKinds.line(entries.map { entry in
            guard let song = engine.songOf(entry) else { return QueueKinds.kind(nil) }
            return engine.kind(song)
        })
    }

    func kinds(_ songs: [Song]) -> String { QueueKinds.line(songs.map(engine.kind)) }

    /// CLA-325 (log only): one line when the status goes to or leaves `.interrupted`, with the
    /// audio session's facts, and one when a `play()` or skip returned ok but the status is
    /// still `.interrupted` at the next poll. Never a line per poll.
    func logInterrupted(_ status: MusicKit.MusicPlayer.PlaybackStatus) {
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
    func logQuality() {
        guard log.isOn else { return }
        let entry = engine.currentEntry
        var offers: [String]?
        if let song = entry.flatMap(engine.songOf) { offers = engine.audioVariants(song) }
        var line = QualityLine(now: engine.audioVariant.map { String(describing: $0) }, offers: offers)
        #if os(iOS)
        // The port's type only, never its name (a name can hold the owner's name).
        if let output = AVAudioSession.sharedInstance().currentRoute.outputs.first {
            line.port = output.portType.rawValue
            line.spatial = output.isSpatialAudioEnabled
            line.channels = output.channels?.count
        }
        #endif
        guard entry.map(engine.entryID) != lastQualityEntry || line != lastQuality else { return }
        lastQualityEntry = entry.map(engine.entryID)
        lastQuality = line
        log.add(line.text)
    }

    /// CLA-236: one line when a poll first finds the song within 1 s of the jump's target, or
    /// that it was not there after 10 s.
    func logJump() {
        guard let jumped else { return }
        guard engine.currentEntry.map(engine.entryID) == jumped.entry else {
            log.add("seek to \(Int(jumped.target)) s not checked: another song")
            self.jumped = nil
            return
        }
        let at = engine.playbackTime, ms = PlayLog.ms(since: jumped.at)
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
    func length(_ entry: Entry?) -> String {
        songSeconds(entry).map { "\(Int($0)) s long" } ?? "unknown length"
    }

    /// CLA-238: a queue entry's length in seconds, when it has one.
    func songSeconds(_ entry: Entry?) -> Double? {
        guard let song = entry.flatMap(engine.songOf) else { return nil }
        return engine.duration(song)
    }

    /// CLA-230: an error for the play log: its domain, code and text. MusicKit's texts hold no
    /// token or email.
    static func describe(_ error: any Error) -> String {
        let e = error as NSError
        return "\(e.domain) \(e.code) \(e.localizedDescription)"
    }
}
