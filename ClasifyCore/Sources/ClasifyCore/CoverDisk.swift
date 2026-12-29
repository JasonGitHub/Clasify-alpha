import Foundation

/// CLA-202 (Jason 17:34 JST 12-12): the iPhone keeps Apple Music covers on disk, so they show
/// at launch before the network answers. Only there: the Mac and Spotify covers stay in memory
/// only (CLAUDE.md). The app gives `ArtworkLoader` a store, or nil for memory only.
public protocol CoverStore: Sendable {
    /// The cover's image bytes, or nil when they are not on disk.
    func data(for coverID: String) async -> Data?
    /// Keeps the cover's image bytes, as the network gave them.
    func store(_ data: Data, for coverID: String) async
    /// The cover is on disk. It counts as a use, so the least-recently-used trim keeps it longer.
    func has(_ coverID: String) async -> Bool
    /// #1355: the covers of the downloaded music (the keep run's IDs). The trim removes them
    /// last; when they alone pass the limit, the limit wins. In memory only: nothing is saved.
    func protect(_ coverIDs: Set<String>) async
}

extension CoverStore {
    public func has(_ coverID: String) async -> Bool { await data(for: coverID) != nil }
    public func protect(_ coverIDs: Set<String>) async {}
}

public enum CoverDisk {
    /// Only Apple Music covers go to disk: https Artwork URLs on `*.mzstatic.com`, which
    /// `CoverURL` allows. A Spotify cover ID or anything else never does. The key is the whole
    /// URL, which names the pixel size too (for example `.../300x300bb.jpg`).
    public static func keeps(_ coverID: String) -> Bool {
        CoverURL.url(for: coverID)?.host?.lowercased().hasSuffix(".mzstatic.com") == true
    }

    /// CLA-416: false for a JPEG with no end mark (FF D9) near its end: a file that is only partly
    /// there. ImageIO can still draw the top of one. Any other kind counts as whole; its decode decides.
    public static func isWhole(_ data: Data) -> Bool {
        guard data.starts(with: [0xFF, 0xD8]) else { return true }
        return data.suffix(1024).range(of: Data([0xFF, 0xD9]), options: .backwards) != nil
    }

    /// A cover: from the disk first, then from the network. A disk copy that does not decode
    /// is skipped. `store` is the network bytes that decoded, for the caller to put on disk
    /// after it shows the image; nil when nothing new goes to disk.
    @MainActor
    public static func load<Image>(
        _ coverID: String, disk: (any CoverStore)?,
        decode: @MainActor (Data) async -> Image?, network: @MainActor () async -> Data?
    ) async -> (image: Image?, store: Data?) {
        let disk = keeps(coverID) ? disk : nil
        if let disk, let data = await disk.data(for: coverID), let image = await decode(data) { return (image, nil) }
        guard let data = await network(), let image = await decode(data) else { return (nil, nil) }
        return (image, disk == nil ? nil : data)
    }

    /// #1355 (log only): the side in pixels that an Apple cover URL names ("…/300x300bb.jpg"
    /// gives 300); 0 for any other.
    public static func side(_ coverID: String) -> Int {
        guard let last = coverID.split(separator: "/").last, let x = last.firstIndex(of: "x"),
              let side = Int(last[..<x]), last[last.index(after: x)...].hasPrefix("\(side)") else { return 0 }
        return side
    }

    /// #1355 (log only): the store's files by cover size, and the covers kept for downloaded music.
    public struct Split: Equatable, Sendable {
        public struct Part: Equatable, Sendable {
            public var files = 0, bytes = 0
        }
        public var small = Part(), large = Part(), other = Part(), unseen = Part(), kept = Part()
        public init() {}
        mutating func add(_ part: WritableKeyPath<Split, Part>, bytes: Int) {
            self[keyPath: part].files += 1
            self[keyPath: part].bytes += bytes
        }
        /// "covers on disk by size: 300 px 40 (1.4 MB), 640 px 12 (1.3 MB), other 0 (0.0 MB),
        /// not seen since start 900 (90.1 MB); kept for downloaded music 6 (0.5 MB)". Counts and MB only.
        public var line: String {
            func part(_ p: Part) -> String { "\(p.files) (" + String(format: "%.1f MB", Double(p.bytes) / 1_000_000) + ")" }
            return "covers on disk by size: 300 px \(part(small)), 640 px \(part(large)), other \(part(other)), "
                + "not seen since start \(part(unseen)); kept for downloaded music \(part(kept))"
        }
    }

    /// CLA-307 (log only): "covers on disk: 82.4 MB of 100 MB, 1234 files, 0 removed, 0 refused;
    /// since start 340 from disk, 25 from network". Removed: files the limit pushed out.
    /// Refused: covers bigger than the limit, never written. No names or URLs.
    public static func line(bytes: Int, limit: Int, files: Int, removed: Int, refused: Int,
                            fromDisk: Int, fromNetwork: Int) -> String {
        func mb(_ n: Int) -> String { String(format: "%.1f", Double(n) / 1_000_000) }
        return "covers on disk: \(mb(bytes)) MB of \(limit / 1_000_000) MB, \(files) files, \(removed) removed, "
            + "\(refused) refused; since start \(fromDisk) from disk, \(fromNetwork) from network"
    }
}

/// Covers on disk, in one folder, at most `limit` bytes: past it the files used least recently
/// go first. Each file is named by a hash of the cover's URL. An actor, so reads and writes run
/// off the main actor. Read and write failures count as "not on disk": a cover then loads from
/// the network, as before.
public actor DiskCoverStore: CoverStore {
    /// 500 MB (Jason 16:29 JST 12-25, #1355; 300 MB from 20:55 JST 12-14, CLA-307; 100 MB from
    /// 17:35 JST 12-12 was full and trimmed on each new cover).
    public static let defaultLimit = 500 * 1_000_000

    private let folder: URL
    private let limit: Int
    private let now: @Sendable () -> Date
    /// Each file's size and last use, read from the folder on the first call.
    private var files: [String: (size: Int, used: Date)]?
    private var total = 0
    /// CLA-307: the play log line (`CoverDisk.line`), nil for none. Counts since app start.
    private let log: (@Sendable (String) -> Void)?
    private var fromDisk = 0, fromNetwork = 0, removed = 0, refused = 0
    /// One line at start. After that, a change waits for a line at most `logInterval` later,
    /// so a full store that trims on each new cover writes one line per interval, not one per
    /// cover. A line that says the same as the last one is not written.
    private let logInterval: Duration
    private var linePending = false
    private var lastLine: String?
    /// #1355: the file names of the covers of the downloaded music (`protect`), in memory only.
    private var protected: Set<String> = []
    /// #1355 (log only): each file's cover side in pixels (300, 640; 0 for any other), learned
    /// from the calls since start: the file name is a hash, so the size is in the URL only.
    private var sides: [String: Int] = [:]
    /// #1355 (log only): the size line comes at the first line, then once each `splitEvery`
    /// on its own timer (build 185: tied to a changed "covers on disk" line, the only one came
    /// before the log's last 500 lines, and the later changed lines fell within its minute).
    public static let splitEvery: Duration = .seconds(60)
    private let splitEvery: Duration
    private var splitTimer = false

    public init(folder: URL, limit: Int = defaultLimit, now: @escaping @Sendable () -> Date = { Date() },
                log: (@Sendable (String) -> Void)? = nil, logInterval: Duration = .seconds(5),
                splitEvery: Duration = DiskCoverStore.splitEvery) {
        self.folder = folder
        self.limit = limit
        self.now = now
        self.log = log
        self.logInterval = logInterval
        self.splitEvery = splitEvery
    }

    /// The store in the app's Caches folder (iOS can empty it when space runs low, and it is
    /// not backed up), or nil when there is none.
    public static func inCaches(limit: Int = defaultLimit) -> DiskCoverStore? {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        return DiskCoverStore(folder: caches.appendingPathComponent("Covers", isDirectory: true), limit: limit,
                              log: { PlayLog.shared.add($0) })
    }

    public func data(for coverID: String) async -> Data? {
        let name = Self.fileName(coverID)
        loadIndex()
        learn(coverID, name)
        guard files?[name] != nil, let data = try? Data(contentsOf: url(name)) else { return nil }
        fromDisk += 1
        changed()
        let used = now()
        files?[name]?.used = used
        try? FileManager.default.setAttributes([.modificationDate: used], ofItemAtPath: url(name).path)
        return data
    }

    /// From the index, with no file read: a use date only (nothing counted for the log). Codex on
    /// #1029: iOS can empty the Caches folder while the app sleeps, so the file must still be
    /// there; a stale index entry goes, and the cover is fetched again.
    public func has(_ coverID: String) async -> Bool {
        let name = Self.fileName(coverID)
        loadIndex()
        learn(coverID, name)
        guard let size = files?[name]?.size else { return false }
        guard FileManager.default.fileExists(atPath: url(name).path) else {
            files?[name] = nil
            total -= size
            return false
        }
        let used = now()
        files?[name]?.used = used
        try? FileManager.default.setAttributes([.modificationDate: used], ofItemAtPath: url(name).path)
        return true
    }

    public func store(_ data: Data, for coverID: String) async {
        guard data.count <= limit else {
            loadIndex()
            refused += 1
            changed()
            return
        }
        let name = Self.fileName(coverID)
        loadIndex()
        learn(coverID, name)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: url(name), options: .atomic)
        } catch { return }
        let used = now()
        try? FileManager.default.setAttributes([.modificationDate: used], ofItemAtPath: url(name).path)
        total -= files?[name]?.size ?? 0
        files?[name] = (data.count, used)
        total += data.count
        fromNetwork += 1
        trim()
        changed()
    }

    public func protect(_ coverIDs: Set<String>) async {
        protected = Set(coverIDs.filter(CoverDisk.keeps).map(Self.fileName))
        for id in coverIDs where CoverDisk.keeps(id) { learn(id, Self.fileName(id)) }
    }

    private func learn(_ coverID: String, _ name: String) {
        if sides[name] == nil { sides[name] = CoverDisk.side(coverID) }
    }

    /// The counts changed: one line follows `logInterval` later, with the counts then.
    private func changed() {
        guard log != nil, !linePending else { return }
        linePending = true
        let interval = logInterval
        Task.detached { [self] in
            try? await Task.sleep(for: interval)
            await self.flush()
        }
    }

    private func flush() {
        linePending = false
        report()
    }

    /// Writes the play log line from the index the store keeps: no folder walk.
    private func report() {
        let line = CoverDisk.line(bytes: total, limit: limit, files: files?.count ?? 0, removed: removed, refused: refused,
                                  fromDisk: fromDisk, fromNetwork: fromNetwork)
        guard line != lastLine else { return }
        lastLine = line
        log?(line)
        startSplits()
    }

    /// #1355 (log only): the size line now, then once each `splitEvery` while the store lives,
    /// so a session over a minute always has one near its end. One pass over the index in
    /// memory each time, in the actor (off the main thread). The timer holds the store weakly.
    private func startSplits() {
        guard log != nil, !splitTimer else { return }
        splitTimer = true
        writeSplit()
        let every = splitEvery
        Task.detached { [weak self] in
            while true {
                try? await Task.sleep(for: every)
                guard let self else { return }
                await self.writeSplit()
            }
        }
    }

    private func writeSplit() { log?(split().line) }

    /// #1355 (log only): the files by cover size, from the index in memory (no folder walk).
    func split() -> CoverDisk.Split {
        var split = CoverDisk.Split()
        for (name, file) in files ?? [:] {
            let side = sides[name]
            let part: WritableKeyPath<CoverDisk.Split, CoverDisk.Split.Part> =
                side == 300 ? \.small : side == 640 ? \.large : side == nil ? \.unseen : \.other
            split.add(part, bytes: file.size)
            if protected.contains(name) { split.add(\.kept, bytes: file.size) }
        }
        return split
    }

    /// The bytes on disk, for the tests.
    func size() -> Int { loadIndex(); return total }

    /// Removes the files used least recently until the folder fits in `limit`: first those
    /// that are not `protected` (#1355), then, only when those alone still pass it, the
    /// protected ones too, least recently used first. The limit wins.
    private func trim() {
        guard total > limit, let all = files else { return }
        let order = all.sorted { a, b in
            let pa = protected.contains(a.key), pb = protected.contains(b.key)
            return pa != pb ? !pa : a.value.used < b.value.used
        }
        for (name, file) in order {
            guard total > limit else { return }
            try? FileManager.default.removeItem(at: url(name))
            files?[name] = nil
            sides[name] = nil
            total -= file.size
            removed += 1
        }
    }

    private func loadIndex() {
        guard files == nil else { return }
        var found: [String: (size: Int, used: Date)] = [:]
        let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey]
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)) ?? []
        for file in urls {
            let values = try? file.resourceValues(forKeys: Set(keys))
            found[file.lastPathComponent] = (values?.fileSize ?? 0, values?.contentModificationDate ?? .distantPast)
        }
        files = found
        total = found.values.reduce(0) { $0 + $1.size }
        report()  // the first read: what the last runs left
    }

    private func url(_ name: String) -> URL { folder.appendingPathComponent(name, isDirectory: false) }

    /// CLA-308 plan-2 (log only): where the cover's file is or would be, for a read that does
    /// not go through the store (no use date written, nothing counted). Only a read: never write here.
    public nonisolated func fileURL(for coverID: String) -> URL {
        folder.appendingPathComponent(Self.fileName(coverID), isDirectory: false)
    }

    /// 32 hex digits: two 64-bit FNV-1a hashes of the URL's bytes, with different starts, so
    /// the name is the same on every launch (Swift's `hashValue` is not) and two URLs never
    /// share a file in practice.
    static func fileName(_ coverID: String) -> String {
        func fnv(_ start: UInt64) -> UInt64 {
            var hash = start
            for byte in coverID.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100000001b3 }
            return hash
        }
        let a = fnv(0xcbf29ce484222325), b = fnv(0x84222325cbf29ce4)
        return String(format: "%016llx%016llx", a, b)
    }
}
