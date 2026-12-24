/// CLA-308 (the phone): Cover Flow's load decisions for the cover loader (`ArtworkLoader`), in
/// plain Swift so tests can run them: the load line (plan 2, step 2), the middle's moves and the
/// visit log (`CoverFlowVisitLog`). The loader keeps the images and runs the loads. It tells this
/// struct what happened and asks it what to do. Times are seconds on any clock that only goes
/// forward. On the Mac (no ring) the loader never calls `look`, so `inVisit` stays false.
public struct CoverFlowLoads: Sendable {
    /// At most this many Cover Flow covers load at a time (CLA-308; plan 2: all of them, not only the ring).
    public static let inFlight = 6
    /// #1114 way A (Jason "yes" 17:11 JST 12-24): a line load that must fetch its cover from the
    /// network leaves the disk reads' `inFlight` and waits on the round trip, not on the phone.
    /// At most this many line loads run at a time, fetches and disk reads together, so at most
    /// this many fetch. On a fresh install the 16 covers a person sees then come in one round.
    public static let fetchesInFlight = 16
    /// The line's limit for fetches and reads together: `fetchesInFlight` on the phone (Jason's
    /// yes was for the iPhone only), `inFlight` elsewhere: one limit of 6 for every load, as
    /// before #1114.
    public var fetchLimit = Self.inFlight

    /// Every Cover Flow load waits in this line, in `AppState.coverFlowLoadOrder` order (drawn
    /// small covers, large covers, the ring), and at most `inFlight` run at a time. Build 90 had
    /// 135 loads in flight, all in one disk line. The playing, next, menu and pay covers do not
    /// wait in it. Empty while Cover Flow is closed.
    public private(set) var line: [String] = []
    private var lineSet: Set<String> = []
    /// The line's loads that run now: at most `fetchLimit`, at most `inFlight` of them disk reads.
    private var lineLoading: Set<String> = []
    /// #1114: the line's loads that fetch from the network now (the others read the disk).
    private var lineFetching: Set<String> = []
    /// #1114 (log only): the most line fetches and disk reads at once in this visit.
    private(set) var mostFetches = 0
    private(set) var mostReads = 0
    /// Covers drawn empty that wait in the line, for the visit log's "taken off the line".
    private var lineAsked: Set<String> = []
    /// After a memory warning, until Cover Flow closes: no ring.
    public private(set) var ringPaused = false
    /// Cover Flow's middle when the loader last looked (nil: closed), and the way the spin went
    /// (+1 or -1, 0 at the start).
    public private(set) var sel: Int?
    public private(set) var way = 0
    /// The play log's Cover Flow counts: the drawn small covers, the moves of the middle, and the
    /// covers drawn empty, each counted once per stay in the drawn set.
    private var moves = 0
    private var drawn: Set<String> = []
    /// The drawn small covers and the large ones around the middle (`coverFlowCovers(large: true)`):
    /// a cover asked outside it is one the strip glides past.
    private var around: Set<String> = []
    /// The covers a person sees at rest, each with its album's small cover
    /// (`coverFlowVisibleCovers`: not the clear ones 7 places out): only these albums count as
    /// blank at a stop (Codex on #967), and either cover of an album ends its blank.
    private var visible: [String: String] = [:]
    /// The albums (by small cover) whose blank at this stop ended, by either cover.
    private var shownAtStop: Set<String> = []
    private var empty: Set<String> = []
    private var emptyCount = 0
    /// CTO 12-18 (build 122 log): drawn covers not in memory that showed their soft copy (part 1),
    /// each counted once per stay in the drawn set. They show a picture, so they are not empty.
    private var soft: Set<String> = []
    private var softCount = 0
    /// CLA-367: the drawn albums with no cover ID (the notes; a read with no network can lose
    /// it), each counted once per stay in the drawn set. `empty` never sees them: they ask no load.
    private var noCover: Set<String> = []
    private var noCoverCount = 0
    /// Why drawn covers were empty in this visit, the covers that were in memory in it, and when
    /// each empty one was first drawn empty.
    public private(set) var visit = CoverFlowVisitLog()
    private var seen: Set<String> = []
    private var missAt: [String: Double] = [:]
    /// The stop log (CLA-308, 12-17): when the middle last moved, a blank cover in this stop,
    /// and the covers asked empty while passed since the last move (each counted once).
    private var movedAt = 0.0
    private var stopBlank = false
    private var passedSince: Set<String> = []

    /// The middle is at rest this long after its last move: the strip's 0.3 s glide, with a margin.
    public static let restAfter = 0.35

    /// `phone`: the iPhone's loader (`ArtworkLoader` with a Cover Flow ring), with way A's
    /// `fetchesInFlight` (#1114). The Mac keeps `inFlight`.
    public init(phone: Bool = false) {
        fetchLimit = phone ? Self.fetchesInFlight : Self.inFlight
    }

    /// Cover Flow shows, so the visit log counts.
    public var inVisit: Bool { sel != nil }

    /// The cover waits its turn in the line.
    public func inLine(_ coverID: String) -> Bool { lineSet.contains(coverID) }

    /// No line load can start: `inFlight` disk reads run, or `fetchLimit` loads in all. A load
    /// starts as a disk read, so a free read place is needed; it becomes a fetch on a disk miss
    /// (`lineFetches`), so the fetches never pass `fetchLimit`.
    public var lineFull: Bool { lineReads >= Self.inFlight || lineLoading.count >= fetchLimit }

    private var lineReads: Int { lineLoading.count - lineFetching.count }

    /// The line's load of the cover runs.
    public func lineLoads(_ coverID: String) -> Bool { lineLoading.contains(coverID) }

    /// The loader looked at the state: Cover Flow's middle (`coverFlowFrame?.sel`, nil when it
    /// does not show), its drawn small covers (`coverFlowCovers(large: false)`) and those with
    /// the large covers around the middle (`coverFlowCovers(large: true)`), the small covers a
    /// person sees at rest (`coverFlowVisibleCovers`), all read only when it shows, and the loads
    /// that run now. Returns the play log lines to write: three when Cover
    /// Flow closed (four when the line fetched, #1114), else none.
    public mutating func look(
        sel new: Int?, drawn newDrawn: () -> Set<String>, around newAround: () -> Set<String>,
        visible newVisible: () -> [String: String], noCover newNoCover: () -> Set<String> = { [] },
        loading: Int, now: Double
    ) -> [String] {
        guard let new else {
            if sel != nil { endStop(at: now) }
            var lines: [String] = sel == nil ? []
                : ["cover flow: \(moves) moves, \(emptyCount) covers drawn empty"
                    + (softCount > 0 ? ", \(softCount) with a soft copy" : "")
                    + (noCoverCount > 0 ? ", no cover ID \(noCoverCount)" : ""), visit.line(), visit.restLine()]
            if sel != nil, mostFetches > 0 { lines.append(lineLog) }
            visit = CoverFlowVisitLog()
            seen = []
            missAt = [:]
            sel = nil
            way = 0
            moves = 0
            drawn = []
            around = []
            visible = [:]
            shownAtStop = []
            empty = []
            emptyCount = 0
            soft = []
            softCount = 0
            noCover = []
            noCoverCount = 0
            ringPaused = false
            mostFetches = 0
            mostReads = 0
            movedAt = 0
            stopBlank = false
            passedSince = []
            return lines
        }
        if sel == nil {
            visit.waiting(loading)  // loads that run as the visit starts (Codex on #867)
            movedAt = now
        }
        if let last = sel, last != new {
            endStop(at: now)
            way = new > last ? 1 : -1
            moves += 1
            visit.moved(at: now)
            if abs(new - last) > 1 { visit.jumped() }
            movedAt = now
            passedSince = []
            shownAtStop = []  // a new stop (not on every look: the loader looks every 250 ms, Codex on #969)
        }
        let moved = sel != new  // also the first look
        sel = new
        around = newAround()
        visible = newVisible()
        let covers = newDrawn()
        let changed = covers != drawn
        if changed {
            drawn = covers
            empty.formIntersection(covers)  // a cover that leaves and comes back counts again
            soft.formIntersection(covers)
            // Build 122 log ("longest empty 45046 ms"): an empty cover that leaves the screen ends
            // its empty time there; off screen it is not seen empty.
            for (id, at) in missAt where !covers.contains(id) {
                visit.emptyEnded(after: now - at)
                missAt[id] = nil
            }
        }
        // CLA-367: read only when the middle moved or the drawn covers changed (a read that
        // lost cover IDs changes them), not on every 250 ms look: it reads the album covers again.
        if moved || changed {
            let bare = newNoCover()
            noCover.formIntersection(bare)  // as `empty`, an album that comes back counts again
            for album in bare where noCover.insert(album).inserted { noCoverCount += 1 }
        }
        return []
    }

    /// The stop log: the middle moves on or Cover Flow closes. The covers around the middle that
    /// are still blank count to `now`, and a stop that lasted counts.
    private mutating func endStop(at now: Double) {
        let rest = movedAt + Self.restAfter
        guard now > rest else { return }
        for (id, at) in missAt where visible[id] == id && !shownAtStop.contains(id) { blankAtStop(now - max(at, rest)) }
        visit.stopEnded(blank: stopBlank)
        stopBlank = false
    }

    private mutating func blankAtStop(_ seconds: Double) {
        guard seconds > 0 else { return }
        visit.blank(for: seconds)
        stopBlank = true
    }

    /// The new line. A cover drawn empty that left it before its load started is never loaded;
    /// the visit log counts it. `idle`: the cover neither loads nor is in memory.
    public mutating func setLine(_ new: [String], idle: (String) -> Bool) {
        guard new != line else { return }
        line = new
        lineSet = Set(new)
        guard !new.isEmpty else {
            lineAsked = []  // Cover Flow closed: its visit line is written already
            return
        }
        let left = lineAsked.subtracting(lineSet)
        if !left.isEmpty {
            visit.tookOff(left.filter(idle).count)
            lineAsked.subtract(left)
        }
    }

    /// A cover drawn from memory.
    public mutating func shown(_ coverID: String) {
        if inVisit { seen.insert(coverID) }
    }

    /// What the loader does with a cover drawn that is not in memory.
    public enum Ask: Sendable, Equatable {
        /// It waits its turn in the line: the loader starts the line.
        case waitInLine
        /// The loader loads it now.
        case loadNow
        /// No load (CLA-308, 12-17): while Cover Flow shows, a cover that is neither wanted nor in
        /// the line is one the strip only draws as it glides past (a big letter jump passes tens
        /// of albums). Its load would wait in the one disk line in front of the covers where the
        /// strip stops. It stays empty while it passes.
        case leave
    }

    /// A cover drawn that is not in memory. `loading`: its load runs already. `wanted`: the
    /// loader keeps it (the playing and next songs', the menu's, the drawn ones, the ring).
    /// `soft`: its soft copy (part 1) shows in its place, so the log does not count it as empty.
    public mutating func missed(_ coverID: String, loading: Bool, wanted: Bool, soft shown: Bool = false, now: Double) -> Ask {
        let waits = lineSet.contains(coverID)
        if waits && !loading { lineAsked.insert(coverID) }
        if inVisit, !around.contains(coverID), passedSince.insert(coverID).inserted { visit.passedEmpty(soft: shown) }
        if shown {
            if drawn.contains(coverID), soft.insert(coverID).inserted { softCount += 1 }
            if inVisit { pictureShows(coverID, now: now) }  // Codex on #997: a soft copy that came after an empty draw
        } else if drawn.contains(coverID), empty.insert(coverID).inserted {
            emptyCount += 1
            if inVisit {
                visit.miss(loading ? .loading : seen.contains(coverID) ? .dropped : .notStarted)
                missAt[coverID] = missAt[coverID] ?? now
            }
        }
        return waits ? .waitInLine : inVisit && !wanted ? .leave : .loadNow
    }

    /// The line's load of the cover started.
    public mutating func lineStarted(_ coverID: String) {
        lineLoading.insert(coverID)
        lineAsked.remove(coverID)
        if inVisit { mostReads = max(mostReads, lineReads) }
    }

    /// #1114: the cover was not on disk, so its load fetches it from the network now. True when
    /// it is the line's load: its disk read place is free, so the loader starts the line.
    public mutating func lineFetches(_ coverID: String) -> Bool {
        guard lineLoading.contains(coverID), lineFetching.insert(coverID).inserted else { return false }
        if inVisit { mostFetches = max(mostFetches, lineFetching.count) }
        return true
    }

    /// A load ended. True when it was the line's, so the loader starts the next one.
    public mutating func loadEnded(_ coverID: String) -> Bool {
        lineFetching.remove(coverID)
        return lineLoading.remove(coverID) != nil
    }

    /// #1114 (log only), a fourth close line when the visit fetched: "cover flow line: most 16
    /// fetches at once (limit 16), most 6 disk reads at once (limit 6)". Counts only, no IDs.
    var lineLog: String {
        "cover flow line: most \(mostFetches) fetches at once (limit \(fetchLimit)), "
            + "most \(mostReads) disk reads at once (limit \(Self.inFlight))"
    }

    /// A load started; `loading` loads run now (all covers, not only Cover Flow's).
    public mutating func started(loading: Int) {
        if inVisit { visit.waiting(loading) }
    }

    /// A cover came from disk: the whole load and its disk part, in seconds.
    public mutating func diskLoad(_ coverID: String, total: Double, disk: Double) {
        if inVisit { visit.diskLoad(coverID, total: total, disk: disk) }
    }

    /// A cover arrived in memory.
    public mutating func arrived(_ coverID: String, now: Double) {
        guard inVisit else { return }
        seen.insert(coverID)
        pictureShows(coverID, now: now)
    }

    /// A picture of the cover shows from `now`: its own, or its soft copy. Its empty time ends,
    /// and its album's blank at this stop (either cover of a visible album ends it).
    private mutating func pictureShows(_ coverID: String, now: Double) {
        if let small = visible[coverID], shownAtStop.insert(small).inserted, let at = missAt[small] {
            blankAtStop(now - max(at, movedAt + Self.restAfter))
        }
        if let at = missAt.removeValue(forKey: coverID) { visit.emptyEnded(after: now - at) }
    }

    /// iOS warned that memory runs low: no ring until Cover Flow closes, and the `ring`'s covers
    /// leave the line (the drawn and large covers stay).
    public mutating func memoryWarning(ring: Set<String>, idle: (String) -> Bool) {
        ringPaused = true
        setLine(line.filter { !ring.contains($0) }, idle: idle)
    }
}
