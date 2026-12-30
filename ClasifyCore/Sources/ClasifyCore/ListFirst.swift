/// #1425 (`Features.listFirst`): the first read of a list gives its names after a short wait, and
/// its covers after them. The library (`AppleMusicLibrary`) runs such a read through here, so the
/// rules test on Linux with a fake catalog. One per library; memory only.
@MainActor
public final class ListFirst {
    /// The app sets it from `Features.listFirst`. Off: every read waits for its covers, as before.
    public var isOn = false
    /// The songs whose covers show first (`AppState.coversWantedFirst`), by song ID.
    public var wanted: @MainActor () -> [String] = { [] }
    /// The covers of a read, for the store (`.coversFound`).
    public var land: @MainActor (CoverLanding) -> Void = { _ in }

    /// The lists whose first read gave its names, and those whose covers still come.
    private var named: Set<String> = []
    private var settling: [String: Task<Void, Never>] = [:]
    /// Goes up at a log out, so a read from before it starts nothing.
    private var generation = 0

    public init() {}

    /// What a catalog read of such a list needs, and gives.
    @MainActor
    public final class Early {
        /// The songs to ask first, by library song ID (`Track.id` with no prefix).
        public let wanted: @MainActor () -> [String]
        /// Takes the covers that came after the names, by library song ID.
        public let found: @MainActor (CatalogCoverReader.Covers) -> Void
        /// The covers that still come (`CatalogCoverReader.coversEarly`), nil when all are in.
        public var rest: Task<CatalogCoverReader.Covers?, Never>?
        /// Waits before each ask, for a list that lets another list's covers go first (`after`).
        public let turn: @MainActor () async -> Void

        init(wanted: @escaping @MainActor () -> [String], found: @escaping @MainActor (CatalogCoverReader.Covers) -> Void,
             turn: @escaping @MainActor () async -> Void) {
            self.wanted = wanted; self.found = found; self.turn = turn
        }

        /// CLA-438: for one song read alone (`Library.resumeSong`): its cover has the same wait as a
        /// list's names. A later one comes with its list's own read.
        public static func oneSong() -> Early { Early(wanted: { [] }, found: { _ in }, turn: {}) }
    }

    /// The next read of `list` is its first one, so it gives its names first. A later one waits for
    /// its covers, as its list already shows.
    public func isFirst(_ list: String) -> Bool { isOn && !named.contains(list) }

    /// `list` is read again, or the store has it from another read: its next read is not a first one.
    public func notFirst(_ list: String) { if isOn { named.insert(list) } }

    /// The first read of `list`. `names` reads it with an `Early`; its answer is this one's. When
    /// covers still come, `full` makes the list again after the last one, with every cover known,
    /// and `settled` takes it; nil when it could not. `whole`: it goes to the store too
    /// (`CoverLanding.tracks`). `after`: a list whose songs are in this one too. Its covers come
    /// first, and this list is not whole before them. `prefix`: a song's store ID is it and its library ID.
    public func read(
        _ list: String, prefix: String, whole: Bool = false, after: String? = nil,
        names: @MainActor (Early) async throws -> [Track],
        full: @escaping @MainActor () async -> [Track]?,
        settled: @escaping @MainActor ([Track]) -> Void
    ) async throws -> [Track] {
        let mine = generation
        land(CoverLanding(list: list, step: .started))
        let early = Early(
            wanted: { [weak self] in self?.wanted().compactMap { $0.hasPrefix(prefix) ? String($0.dropFirst(prefix.count)) : nil } ?? [] },
            found: { [weak self] part in
                let covers = Dictionary(uniqueKeysWithValues: part.covers.map { (prefix + $0.key, $0.value) })
                self?.land(CoverLanding(list: list, step: .found, covers: covers))
            },
            turn: { [weak self] in if let after { await self?.settled(after) } })
        let tracks: [Track]
        do {
            tracks = try await names(early)
        } catch {
            if mine == generation { land(CoverLanding(list: list, step: .ended)) }
            throw error
        }
        guard mine == generation else { return tracks }
        named.insert(list)
        let rest = early.rest
        guard rest != nil || after.map({ settling[$0] != nil }) == true else {
            land(CoverLanding(list: list, step: .ended))
            return tracks
        }
        settling[list] = Task { [weak self] in
            if let rest, await rest.value == nil { return }  // a log out
            await early.turn()
            guard !Task.isCancelled else { return }
            let tracks = await full()
            guard !Task.isCancelled, let self else { return }
            self.settling[list] = nil
            guard let tracks else { return self.land(CoverLanding(list: list, step: .ended)) }
            settled(tracks)
            var end = CoverLanding(list: list, tracks: tracks)
            if whole { end.tracks = tracks }
            self.land(end)
        }
        return tracks
    }

    /// Waits until the covers of every such read are in: for a read that needs all of them.
    public func settled() async {
        for read in settling.values { await read.value }
    }

    /// Waits until the covers of `list` are in. True when they were still on their way.
    @discardableResult public func settled(_ list: String) async -> Bool {
        guard let read = settling[list] else { return false }
        await read.value
        return true
    }

    /// A log out: no more covers come, and the next reads are first reads again.
    public func forget() {
        settling.values.forEach { $0.cancel() }
        settling = [:]
        named = []
        generation += 1
    }
}

extension CoverLanding {
    /// The end of a read: each song's cover in `tracks`, or that it has none.
    init(list: String, tracks: [Track]) {
        self.init(list: list, step: .ended)
        for t in tracks {
            if let small = t.coverID { covers[t.id] = CatalogCover(small: small, large: t.largeCoverID ?? small) }
            else if !t.coverUnknown { none.insert(t.id) }
        }
    }
}

extension AppState {
    /// How many albums on each side of the selected one get their covers first.
    static let coversWantedNear = 12

    /// #1425: the songs whose covers show now, for a first read to ask first: the playing song, then
    /// on Albums and Cover Flow the first song of the albums around the selected one, nearest first.
    public var coversWantedFirst: [String] {
        let playing = current.map { [$0.track] } ?? []
        guard let frame = coverFlowFrame ?? (top.screen == .albums ? top : nil) else { return playing }
        let list = frame.screen == .albums ? albums : coverFlowAlbums
        let near = (0...Self.coversWantedNear).flatMap { $0 == 0 ? [frame.sel] : [frame.sel + $0, frame.sel - $0] }
        return playing + near.filter(list.indices.contains).compactMap { albumSongs(list[$0].id).first?.id }
    }
}
