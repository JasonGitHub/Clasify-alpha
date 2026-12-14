import Foundation

/// CLA-202 (Jason 17:34 JST 12-12): the iPhone keeps Apple Music covers on disk, so they show
/// at launch before the network answers. Only there: the Mac and Spotify covers stay in memory
/// only (CLAUDE.md). The app gives `ArtworkLoader` a store, or nil for memory only.
public protocol CoverStore: Sendable {
    /// The cover's image bytes, or nil when they are not on disk.
    func data(for coverID: String) async -> Data?
    /// Keeps the cover's image bytes, as the network gave them.
    func store(_ data: Data, for coverID: String) async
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
}

/// Covers on disk, in one folder, at most `limit` bytes: past it the files used least recently
/// go first. Each file is named by a hash of the cover's URL. An actor, so reads and writes run
/// off the main actor. Read and write failures count as "not on disk": a cover then loads from
/// the network, as before.
public actor DiskCoverStore: CoverStore {
    /// 100 MB (Jason 17:35 JST 12-12).
    public static let defaultLimit = 100 * 1_000_000

    private let folder: URL
    private let limit: Int
    private let now: @Sendable () -> Date
    /// Each file's size and last use, read from the folder on the first call.
    private var files: [String: (size: Int, used: Date)]?
    private var total = 0

    public init(folder: URL, limit: Int = defaultLimit, now: @escaping @Sendable () -> Date = { Date() }) {
        self.folder = folder
        self.limit = limit
        self.now = now
    }

    /// The store in the app's Caches folder (iOS can empty it when space runs low, and it is
    /// not backed up), or nil when there is none.
    public static func inCaches(limit: Int = defaultLimit) -> DiskCoverStore? {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        return DiskCoverStore(folder: caches.appendingPathComponent("Covers", isDirectory: true), limit: limit)
    }

    public func data(for coverID: String) async -> Data? {
        let name = Self.fileName(coverID)
        loadIndex()
        guard files?[name] != nil, let data = try? Data(contentsOf: url(name)) else { return nil }
        let used = now()
        files?[name]?.used = used
        try? FileManager.default.setAttributes([.modificationDate: used], ofItemAtPath: url(name).path)
        return data
    }

    public func store(_ data: Data, for coverID: String) async {
        guard data.count <= limit else { return }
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
        trim()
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
    }

    private func url(_ name: String) -> URL { folder.appendingPathComponent(name, isDirectory: false) }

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
