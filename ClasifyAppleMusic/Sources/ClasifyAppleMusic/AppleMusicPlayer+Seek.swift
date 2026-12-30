import ClasifyCore
import Foundation

/// `EnginePlayer`, the seek: one jump at the scrub's end, set off the main actor (`SeekOwner`),
/// and the way back when a jump lost the song. The state is in the class (`AppleMusicPlayer.swift`).
extension EnginePlayer {
    /// Drops a waiting jump (`seeks.cancel()`). CLA-236: the play log says which scrub ended so,
    /// and the check of a jump already sent stops: a new song's time is not its target.
    func dropSeek(_ why: String) {
        if let target = seeks.value { log.add("scrub end: jump to \(Int(target)) s dropped by \(why)") }
        seeks.cancel()
        seekOwner.drop()  // CLA-238: a set that runs ends as dropped
        scrub = nil
        jumped = nil
        jumpWatch = nil
        recovering = false
        playAfterSet = false
    }

    /// CLA-236: the jump at the scrub's end, with play log lines: the target and how long after
    /// the scrub's last and first steps, and how long setting `playbackTime` held the main actor.
    func jump(to seconds: Double) {
        if let scrub {
            log.add("scrub end: jump to \(Int(seconds)) s, \(PlayLog.ms(since: scrub.last)) ms after the last step, "
                + "\(PlayLog.ms(since: scrub.first)) ms after the first")
        }
        scrub = nil
        if seekOwner.busy { log.add("seek to \(Int(seconds)) s waits for the set that runs") }
        seekOwner.send(seconds)
    }

    /// CLA-238: no set while the player has no entry, or plays another song than the jump's.
    /// It runs on the main actor with no set running, so its reads do not wait.
    func allowSeek(_ seconds: Double) -> Bool {
        let entry = engine.currentEntry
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
        log.add("seek setting playbackTime to \(Int(seconds)) s of \(length(entry)), off the main actor")
        seekLength = songSeconds(entry)
        return true
    }

    /// CLA-238: a set ended. A dropped one (a load, a stop or a skip came) is not checked.
    func seekDone(_ seconds: Double, ms: Int, dropped: Bool) {
        guard !dropped else { return log.add("seek to \(Int(seconds)) s set in \(ms) ms, after a load, stop or skip: not checked") }
        let entry = engine.currentEntry
        log.add("seek sent: playbackTime set in \(ms) ms, reads \(Int(engine.playbackTime)) s")
        jumped = log.isOn ? (seconds, ContinuousClock.now, entry.map(engine.entryID)) : nil
        jumpWatch = JumpWatch(target: seconds, track: seekTrack, length: seekLength ?? songSeconds(entry), retried: recovering)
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
            do { try await engine.play() } catch {
                log.add("seek recovery play() failed: \(Self.describe(error))")
                // As in `resume()`: the user sees the failure, not a song that seems to play (Codex on #737).
                return fail("Apple Music can’t play now", id: id, load: false, note: .musicKitError((error as NSError).code))
            }
            if id != loadID && stopped { engine.stop() }  // stop() ran during play()
            else if !wantsPlay { engine.pause() }  // a pause came during play()
        }
    }

    /// CLA-238: a jump lost the song (no entry, paused or stopped). Builds the queue again at that
    /// song, as a load does, and jumps once more. A second loss is a playback failure.
    func recover(_ watch: JumpWatch) {
        jumpWatch = nil
        guard let track = watch.track, let row = queueIDs.firstIndex(of: track) else {
            log.add("seek lost the song at \(Int(watch.target)) s, and it is not in our queue: playback failed")
            lastPlaying = false
            return fail("That song can’t play here", id: loadID, load: false)
        }
        log.add("seek lost the song at \(Int(watch.target)) s: queue built again at \(log.song(track)), jump again")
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
                try await engine.prepareToPlay()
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
                    if forward { _ = try? await engine.skipToNextEntry() } else { _ = try? await engine.skipToPreviousEntry() }
                }
                guard id == loadID else { return }
                guard let seek else { return playAfterRecovery(id) }
                // A seek after the skips is for the song that they reached (Codex on #737).
                seekTrack = engine.currentEntry.flatMap(storeID)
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
}
