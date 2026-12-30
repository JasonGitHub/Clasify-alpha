import ClasifyCore
import Foundation

/// `EnginePlayer`, the queue: our own order in MusicKit's queue, its top-ups, its reorder in
/// place, the offline filter and the own Prev. The state is in the class
/// (`AppleMusicPlayer.swift`).
extension EnginePlayer {
    /// CLA-245: where the current entry is in the queue's entries.
    func currentIndex() -> Int? {
        guard let current = engine.currentEntry else { return nil }
        return engine.entries.firstIndex { engine.entryID($0) == engine.entryID(current) }
            .map { engine.entries.distance(from: engine.entries.startIndex, to: $0) }
    }

    var shape: QueueOrder.Shape { QueueOrder.Shape(shuffle: shuffle, repeatMode: repeatMode) }

    /// CLA-233: queues `songs` (a list, in list order) in our own order (`QueueOrder`), with
    /// row `row` always the first entry: with a big queue, MusicKit played entry 0 (or its own
    /// shuffle) first and applied the start entry seconds later. MusicKit's shuffle stays off.
    /// Repeat is set before the queue. CLA-242: the queue holds only the picked song
    /// (`QueueOrder.split`); `topUp` adds the others in steps of 25 while it plays.
    func setQueue(_ songs: [Song], ids: [String], from row: Int, load id: Int) {
        var random = SystemRandomNumberGenerator()
        let order = QueueOrder.order(count: songs.count, start: row, shape: shape, using: &random)
        let ordered = QueueOrder.split(order).start.map { songs[$0] }
        guard let first = ordered.first else { return }
        (queueSongs, queueIDs, queueFirst, queueShape) = (songs, ids, row, shape)
        (queueOrder, queueQueued) = (order, ordered.count)
        (addWait, reorderWait, addedAt, lastAddAt) = (nil, nil, nil, nil)
        queueSetAt = .now
        (seenEntries, playingPoll) = (nil, nil)  // CLA-352 (log only)
        addedIDs = [engine.songID(first)]  // CLA-352 (log only)
        queueSetBy = id  // CLA-323: from here on, a failure of this load leaves the old song stopped
        engine.setModes(repeatMode)
        log.add("player load \(id) modes shuffle \(shuffle) (ours) repeat \(repeatMode.rawValue), "
            + "queue \(order.count) from row \(row), start with \(ordered.count)")
        engine.setQueue(ordered, startingAt: first)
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
    func topUp(_ id: Int, why: String) {
        guard id == loadID, !stopped, queueQueued < queueOrder.count else { addWait = nil; return }
        let before = engine.entries.count
        let waiting = addWait?.id == id
        // The entries that we queued, not the count MusicKit shows: that can lag (CLA-243).
        let index = currentIndex()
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
        let playing = engine.currentEntry.map(engine.entryID)
        let added = queueOrder[rows].map { queueSongs[$0] }
        let started = ContinuousClock.now
        engine.append(added)
        let after = engine.entries.count
        seenEntries = (id, after)  // CLA-352 (log only): our own add is no change to report
        addedIDs.formUnion(added.map(engine.songID))  // CLA-352 (log only)
        (addedAt, lastAddAt) = (.now, .now)
        queueQueued = rows.upperBound
        log.add("player load \(id) top up (\(why)): \(rows.count) songs, entries \(before) -> \(after) in \(PlayLog.ms(since: started)) ms, "
            + "index \(index.map(String.init) ?? "-"), "
            + "current entry \(engine.currentEntry.map(engine.entryID) == playing ? "kept" : "changed to \(log.entry(engine.currentEntry.map(engine.entryID)))"), "
            + "waited \(PlayLog.ms(since: since)) ms, \(queueQueued) of \(queueOrder.count) queued")
        if log.isOn {  // CLA-352 (log only): the kinds of song that we added, in queue order
            let known = added.filter { engine.catalogID($0) != nil }.count
            log.add("player load \(id) top up kinds: added \(kinds(added)), "
                + "catalog ID known \(known) of \(added.count)")
        }
    }

    /// CLA-233: Shuffle or Repeat changed while a queue plays, so the order's shape changed. The
    /// song that plays now keeps playing: the queue's entries change in place, with no new queue
    /// and no prepareToPlay, so there is no silence. The song becomes the first entry, and the
    /// rest of the list follows in the new order. Nothing when the shape is the same, during a
    /// load (the load checks at its end), after a stop, or after a newer load or stop.
    func reorder(_ id: Int) async {
        guard id == loadID, hasQueue, !loading, !stopped, shape != queueShape, queueSongs.count > 1,
              let current = nowPlaying, let row = queueIDs.firstIndex(of: current) else {
            reorderWait = nil  // CLA-243: nothing to wait for (a newer load, a stop, or the shape is back)
            return
        }
        // CLA-243: write only when MusicKit shows the entries that we queued; else the poll tries again.
        let seen = engine.entries.count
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
        guard let playing = engine.currentEntry, let index = engine.entries.firstIndex(where: { engine.entryID($0) == engine.entryID(playing) }) else {
            return log.add("player reorder skipped: no current entry")  // the next pick uses the new shape
        }
        var random = SystemRandomNumberGenerator()
        let order = QueueOrder.order(count: queueSongs.count, start: row, shape: shape, using: &random)
        // CLA-245: the song, then the next step of the new order; `topUp` adds the rest near the end.
        let next = QueueOrder.topUpRows(count: order.count, queued: 1)
        let after = order[next].map { queueSongs[$0] }
        addedIDs.formUnion(order[next].map { engine.songID(queueSongs[$0]) })  // CLA-352 (log only)
        engine.replace(after: index, with: after)
        engine.remove(before: index)
        (queueFirst, queueShape) = (row, shape)
        (queueOrder, queueQueued, addWait) = (order, next.upperBound, nil)  // a top-up that waited is for the old order
        syncWhole()  // CLA-396 (Codex on #1152)
        seenEntries = (id, engine.entries.count)  // CLA-352 (log only): our own change
        log.add("player reorder in place: shuffle \(shuffle) repeat \(repeatMode.rawValue), \(engine.entries.count) entries, "
            + "\(queueQueued) of \(queueOrder.count) queued, "
            + "current entry \(engine.currentEntry.map(engine.entryID) == engine.entryID(playing) ? "kept" : "changed to \(log.entry(engine.currentEntry.map(engine.entryID)))")")
    }

    /// CLA-396: offline with a known downloaded set (Offline Mode, or no network), a queue that
    /// started online, or before the set came or changed, keeps only the downloaded songs of the
    /// same list. In place, as `reorder`: the playing entry stays (never removed or started
    /// again), the entries after it become the downloaded songs in the same order
    /// (`DownloadedSet.offlineQueue`, from the load's whole list), and the earlier ones go. Top-ups
    /// and the own Prev then use the kept songs. Back online nothing changes until the next pick.
    func offlineFilter(_ id: Int) {
        guard id == loadID, hasQueue, !loading, !stopped, let set = downloadedNow(), set != offlineSet, let whole,
              nowPlaying != nil else { return }
        let since = offlineWait ?? .now
        switch QueueOrder.settle(queued: queueQueued, seen: engine.entries.count, waitedMs: PlayLog.ms(since: since)) {
        case .wait:
            if offlineWait == nil { log.add("player offline queue waits: \(queueQueued) queued, MusicKit shows \(engine.entries.count)") }
            offlineWait = since
            return
        case .giveUp:
            (offlineSet, offlineWait) = (set, nil)  // no more tries for this set; a failure still skips
            return log.add("player offline queue gave up after \(PlayLog.ms(since: since)) ms")
        case .write:
            offlineWait = nil
        }
        guard let entry = engine.currentEntry, let index = engine.entries.firstIndex(where: { engine.entryID($0) == engine.entryID(entry) }) else {
            return log.add("player offline queue skipped: no current entry")  // the next poll tries again
        }
        // The entries are the order's first `queueQueued` rows (settled above), so the playing
        // occurrence is the order's row at the entry's place (Codex on #1152: a song twice).
        guard queueOrder.indices.contains(index), queueWhole.indices.contains(queueOrder[index]) else {
            return log.add("player offline queue skipped: entry \(index + 1) not in the order")
        }
        let playing = queueWhole[queueOrder[index]]
        let rows = whole.songs.map { (id: engine.storeID($0), catalog: engine.catalogID($0)) }
        let kept = set.offlineQueue(rows, order: whole.order, playing: playing, repeatAll: repeatMode == .all)
        let songs = kept.rows.map { whole.songs[$0] }, ids = kept.rows.map { whole.ids[$0] }
        let next = QueueOrder.topUpRows(count: kept.order.count, queued: 1)
        let after = kept.order[next].map { songs[$0] }
        addedIDs.formUnion(kept.order[next].map { engine.songID(songs[$0]) })  // CLA-352 (log only)
        engine.replace(after: index, with: after)
        engine.remove(before: index)
        (queueSongs, queueIDs, queueFirst) = (songs, ids, kept.first)
        (queueOrder, queueQueued, addWait) = (kept.order, next.upperBound, nil)
        (queueWhole, offlineSet) = (kept.rows, set)
        seenEntries = (id, engine.entries.count)  // CLA-352 (log only): our own change
        log.add("player offline queue in place: \(kept.rows.count) of \(whole.songs.count) rows kept, "
            + "\(engine.entries.count) entries, \(queueQueued) of \(queueOrder.count) queued, "
            + "current entry \(engine.currentEntry.map(engine.entryID) == engine.entryID(entry) ? "kept" : "changed")")
    }

    /// CLA-396 (Codex on #1152): a reorder (Shuffle or Repeat changed) or a requeue gave the queue a
    /// new order: the whole list's order follows, so the offline filter keeps it. While the queue
    /// is filtered, its order is over the kept songs: the whole list's order is that, by their rows
    /// in the whole list (the songs left out stay out, as they were not downloaded).
    func syncWhole() {
        guard let whole else { return }
        self.whole?.order = DownloadedSet.wholeOrder(queueOrder, rows: queueWhole, previous: whole.order)
    }

    /// CLA-396: while the offline filter is on, a song that cannot play goes on to the next
    /// entry (a downloaded song) when there is one. False when there is none, or online: the
    /// caller then fails or ends as before.
    func offlineSkip() -> Bool {
        guard downloadedNow() != nil, offlineSet != nil, hasQueue, !stopped, let index = currentIndex() else { return false }
        func step() -> QueueOrder.OfflineSkip {
            QueueOrder.offlineSkip(index: index, entries: engine.entries.count, queued: queueQueued, count: queueOrder.count)
        }
        if step() == .topUpFirst { topUp(loadID, why: "offline skip") }  // #1286: the rows not queued yet
        guard step() == .next else { return false }
        log.add("player offline skip: entry \(index + 1) of \(engine.entries.count) could not play, next entry")
        lastPlaying = false
        let id = loadID
        Task {
            var skipped = false
            do {
                try await engine.skipToNextEntry()
                skipped = true
                guard id == loadID, !stopped, wantsPlay else { return }
                try await engine.play()
                // As in `playAfterRecovery`: a stop or a pause that came during `play()` wins (Codex on #1152).
                if id != loadID && stopped { engine.stop() } else if !wantsPlay { engine.pause() }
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
    func ownPrevRow() -> Int? {
        if let current = nowPlaying, let playing = queueIDs.firstIndex(of: current),
           let row = QueueOrder.prevRow(playing: playing, first: queueFirst, shape: queueShape) {
            return row
        }
        return QueueOrder.wrapRow(order: queueOrder, queued: queueQueued, index: currentIndex(),
                                  repeatAll: repeatMode == .all)
    }

    /// CLA-233: a new queue of the same list from row `row`, at `time` (nil: the song's start),
    /// for the own Prev on the queue's first song (`QueueOrder.prevRow`), run as a load of that song, so Pause, Stop, Next, Prev and a seek during it wait for it
    /// (Codex on #736). Its play log line says how long the music was silent.
    func requeue(_ id: Int, from row: Int, at time: Double?, why: String, then skips: [Bool] = [], seek: Double? = nil) async {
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
}
