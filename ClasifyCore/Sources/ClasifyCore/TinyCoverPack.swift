import Foundation

/// Tiny on disk (Jason decided 2026-12-19 15:34 JST): the iPhone keeps Cover Flow's small copies
/// (`CoverFlowTiny`, 128 px) in one file in its Caches folder (`tinyCovers.bin`), so after a
/// launch they are there before a first Cover Flow visit, with no decode. This is the file's
/// layout, plain bytes, so it tests on Linux. The pictures are raw pixels: 8-bit BGRA,
/// premultiplied (the format `TinyCoverTier.scaled` makes). All numbers little-endian.
///
///     "MPTC"  version u16  side u16  count u32
///     count x (key length u16, key UTF-8, width u16, height u16, bytes per row u32)
///     count x pixels (bytes per row x height each, in the same order)
///
/// The index comes first, so a reader that maps the file touches only its first pages until a
/// copy is drawn. Any fault makes the whole file as absent: the copies are built again.
public enum TinyCoverPack {
    public static let name = "tinyCovers.bin"
    static let magic = Array("MPTC".utf8)
    public static let version: UInt16 = 1
    /// At most this many copies in the file (~131 MB at 64 KB each): the nearest first.
    public static let maxCopies = 2000

    /// One copy to write.
    public struct Copy: Equatable, Sendable {
        public let key: String
        public let width: Int
        public let height: Int
        public let bytesPerRow: Int
        public let pixels: Data

        public init(key: String, width: Int, height: Int, bytesPerRow: Int, pixels: Data) {
            self.key = key
            self.width = width
            self.height = height
            self.bytesPerRow = bytesPerRow
            self.pixels = pixels
        }
    }

    /// One copy's numbers, without its pixels: what the streamed write (`stream`) knows first.
    public struct Head: Equatable, Sendable {
        public let key: String
        public let width: Int
        public let height: Int
        public let bytesPerRow: Int
        public var length: Int { bytesPerRow * height }

        public init(key: String, width: Int, height: Int, bytesPerRow: Int) {
            self.key = key
            self.width = width
            self.height = height
            self.bytesPerRow = bytesPerRow
        }
    }

    /// One copy in a file: where its pixels are, from the file's start.
    public struct Entry: Equatable, Sendable {
        public let key: String
        public let width: Int
        public let height: Int
        public let bytesPerRow: Int
        public let offset: Int
        public var length: Int { bytesPerRow * height }
    }

    /// The file's bytes for `copies` (at most `maxCopies`, in order; a copy whose numbers do not
    /// fit the layout is left out).
    public static func encode(_ copies: [Copy]) -> Data {
        let kept = Array(copies.filter(fits).prefix(maxCopies))
        var out = Data(magic)
        put(&out, version)
        put(&out, UInt16(CoverFlowTiny.side))
        put(&out, UInt32(kept.count))
        for copy in kept {
            let key = Data(copy.key.utf8)
            put(&out, UInt16(key.count))
            out.append(key)
            put(&out, UInt16(copy.width))
            put(&out, UInt16(copy.height))
            put(&out, UInt32(copy.bytesPerRow))
        }
        for copy in kept { out.append(copy.pixels) }
        return out
    }

    /// The heads the file keeps: those that fit, at most `maxCopies`, in order (as `encode`).
    public static func kept(_ heads: [Head]) -> [Head] {
        Array(heads.filter { !$0.key.isEmpty && $0.key.utf8.count <= Int(UInt16.max)
            && fits(width: $0.width, height: $0.height, bytesPerRow: $0.bytesPerRow) }.prefix(maxCopies))
    }

    /// CTO on #1070: the same bytes as `encode`, written in pieces, so only one copy's pixels are
    /// in memory at a time: the index of `heads` (give `kept(heads)`), then each copy's pixels
    /// from `pixels`. A copy whose pixels do not come, or are not its length, stops the write
    /// (`StreamFault`): the old file stays. The number of bytes written.
    @discardableResult
    public static func stream(_ heads: [Head], pixels: (Head) -> Data?, write: (Data) throws -> Void) throws -> Int {
        var index = Data(magic)
        put(&index, version)
        put(&index, UInt16(CoverFlowTiny.side))
        put(&index, UInt32(heads.count))
        for head in heads {
            let key = Data(head.key.utf8)
            put(&index, UInt16(key.count))
            index.append(key)
            put(&index, UInt16(head.width))
            put(&index, UInt16(head.height))
            put(&index, UInt32(head.bytesPerRow))
        }
        try write(index)
        var written = index.count
        for head in heads {
            guard let data = pixels(head), data.count == head.length else { throw StreamFault() }
            try write(data)
            written += data.count
        }
        return written
    }

    /// A copy's pixels did not come while the file was written.
    public struct StreamFault: Error {}

    /// The copies in `bytes`, or nil when anything is wrong (the file is then as absent).
    public static func index(_ bytes: UnsafeRawBufferPointer) -> [Entry]? {
        var at = 0
        func read<T: FixedWidthInteger>(_: T.Type) -> T? {
            guard at + MemoryLayout<T>.size <= bytes.count else { return nil }
            let value = bytes.loadUnaligned(fromByteOffset: at, as: T.self)
            at += MemoryLayout<T>.size
            return T(littleEndian: value)
        }
        guard bytes.count >= magic.count, Array(bytes[0..<magic.count]) == magic else { return nil }
        at = magic.count
        guard read(UInt16.self) == version, read(UInt16.self) == UInt16(CoverFlowTiny.side),
              let count = read(UInt32.self).map(Int.init), count <= maxCopies else { return nil }
        var heads: [(key: String, width: Int, height: Int, bytesPerRow: Int)] = []
        heads.reserveCapacity(count)
        for _ in 0..<count {
            guard let keyLength = read(UInt16.self).map(Int.init), keyLength > 0, at + keyLength <= bytes.count,
                  let key = String(bytes: UnsafeRawBufferPointer(rebasing: bytes[at..<at + keyLength]), encoding: .utf8)
            else { return nil }
            at += keyLength
            guard let width = read(UInt16.self).map(Int.init), let height = read(UInt16.self).map(Int.init),
                  let bytesPerRow = read(UInt32.self).map(Int.init) else { return nil }
            heads.append((key, width, height, bytesPerRow))
        }
        var entries: [Entry] = []
        entries.reserveCapacity(count)
        for head in heads {
            let entry = Entry(key: head.key, width: head.width, height: head.height, bytesPerRow: head.bytesPerRow, offset: at)
            guard fits(width: entry.width, height: entry.height, bytesPerRow: entry.bytesPerRow),
                  at + entry.length <= bytes.count else { return nil }
            at += entry.length
            entries.append(entry)
        }
        guard at == bytes.count else { return nil }
        return entries
    }

    static func fits(_ copy: Copy) -> Bool {
        !copy.key.isEmpty && copy.key.utf8.count <= Int(UInt16.max)
            && fits(width: copy.width, height: copy.height, bytesPerRow: copy.bytesPerRow)
            && copy.pixels.count == copy.bytesPerRow * copy.height
    }

    static func fits(width: Int, height: Int, bytesPerRow: Int) -> Bool {
        (1...CoverFlowTiny.side).contains(width) && (1...CoverFlowTiny.side).contains(height)
            && bytesPerRow >= width * 4 && bytesPerRow <= CoverFlowTiny.side * 4 * 4
    }

    private static func put<T: FixedWidthInteger>(_ out: inout Data, _ value: T) {
        withUnsafeBytes(of: value.littleEndian) { out.append(contentsOf: $0) }
    }
}

/// When the phone writes the small copies' file (the rules of `CoverIDWrites`): only when the
/// copies changed since the last write and then held still for `settle`, never while a build
/// runs, at most once a minute, and
/// only while nothing moves on screen (no glide, no screen move; CTO 12-19), or at once when
/// the app leaves the front.
public struct TinyCoverWrites: Equatable, Sendable {
    public static let every = 60.0
    /// CTO on #1070: no write while copies still come in (a build or the first-run fetch adds
    /// them): the copies must have held still this long first (not when leaving).
    public static let settle = 30.0
    var written = 0
    var writtenAt = -Double.infinity
    var seen = 0
    var seenAt = -Double.infinity

    public init() {}

    /// `version` counts the changes of the copies in memory (0: none since launch or the read).
    /// True: write now (the copies of `version`).
    public mutating func step(version: Int, now: Double, building: Bool, still: Bool, leaving: Bool) -> Bool {
        if version != seen {
            seen = version
            seenAt = now
        }
        guard version != written, !building,
              leaving || (still && now - writtenAt >= Self.every && now - seenAt >= Self.settle) else { return false }
        written = version
        writtenAt = now
        return true
    }

    /// A sign-out removed the file: the next copies are new.
    public mutating func removed() { self = TinyCoverWrites() }
}
