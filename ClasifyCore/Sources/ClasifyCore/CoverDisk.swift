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
}

extension CoverStore {
    public func has(_ coverID: String) async -> Bool { await data(for: coverID) != nil }
}

public enum CoverDisk {
    /// Only Apple Music covers go to disk: https Artwork URLs on `*.mzstatic.com`, which
    /// `CoverURL` allows. A Spotify cover ID or anything else never does. The key is the whole
    /// URL, which names the pixel size too (for example `.../300x300bb.jpg`).
    public static func keeps(_ coverID: String) -> Bool {
        CoverURL.url(for: coverID)?.host?.lowercased().hasSuffix(".mzstatic.com") == true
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
    /// 300 MB (Jason 20:55 JST 12-14, CLA-307; 100 MB from 17:35 JST 12-12 was full and trimmed on each new cover).
    public static let defaultLimit = 300 * 1_000_000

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

    public init(folder: URL, limit: Int = defaultLimit, now: @escaping @Sendable () -> Date = { Date() },
                log: (@Sendable (String) -> Void)? = nil, logInterval: Duration = .seconds(5)) {
        self.folder = folder
        self.limit = limit
        self.now = now
        self.log = log
        self.logInterval = logInterval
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
    }

    /// The bytes on disk, for the tests.
    func size() -> Int { loadIndex(); return total }

    /// Removes the files used least recently until the folder fits in `limit`.
    private func trim() {
        guard total > limit, let all = files else { return }
        for (name, file) in all.sorted(by: { $0.value.used < $1.value.used }) {
            guard total > limit else { return }
            try? FileManager.default.removeItem(at: url(name))
            files?[name] = nil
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
