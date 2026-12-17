import Foundation

/// CLA-308 plan-2 (log only, CTO 12-17): one measure on the iPhone, once after launch, of how
/// long a small picture of every Cover Flow item takes to make from the cover files on disk, at
/// the two sizes in question (96 and 128 px), and its memory. The pictures are dropped at once:
/// nothing is drawn from them. Counts and times only: no names, no URLs.
public enum TinyCoverMeasure {
    /// The sizes measured, in pixels (the longer side).
    public static let sides = [96, 128]

    /// One size's result.
    public struct Size: Sendable, Equatable {
        public let side: Int
        /// Pictures made.
        public let made: Int
        /// Seconds to decode all of them (file reads not included: `Reads`).
        public let seconds: Double
        /// Decoded bytes of all of them.
        public let bytes: Int
        public init(side: Int, made: Int, seconds: Double, bytes: Int) {
            self.side = side
            self.made = made
            self.seconds = seconds
            self.bytes = bytes
        }
    }

    /// Where each item's picture came from.
    public struct Sources: Sendable, Equatable {
        public var small = 0, large = 0, missing = 0, failed = 0
        public init(small: Int = 0, large: Int = 0, missing: Int = 0, failed: Int = 0) {
            self.small = small
            self.large = large
            self.missing = missing
            self.failed = failed
        }
    }

    /// File reading, measured apart from the decode: each file is read once and both sizes are
    /// made from the same bytes, so the second size does not read from the file cache.
    public struct Reads: Sendable, Equatable {
        /// Files read.
        public let files: Int
        /// Seconds for all of them.
        public let seconds: Double
        public init(files: Int, seconds: Double) {
            self.files = files
            self.seconds = seconds
        }
    }

    /// "tiny covers: 600 items, on one thread; read 580 files in 900 ms (1.6 ms each); 96 px: 580
    /// decoded in 1840 ms (3.2 ms each), 20.9 MB; 128 px: 580 decoded in 2100 ms (3.6 ms each),
    /// 37.1 MB; from small files 570, large files 10, not on disk 20, did not decode 0".
    public static func line(items: Int, reads: Reads, sizes: [Size], from sources: Sources) -> String {
        func each(_ seconds: Double, _ count: Int) -> String {
            count > 0 ? String(format: "%.1f", seconds * 1000 / Double(count)) : "-"
        }
        func ms(_ seconds: Double) -> Int { Int((seconds * 1000).rounded()) }
        let read = "read \(reads.files) files in \(ms(reads.seconds)) ms (\(each(reads.seconds, reads.files)) ms each)"
        let parts = sizes.map { size in
            "\(size.side) px: \(size.made) decoded in \(ms(size.seconds)) ms (\(each(size.seconds, size.made)) ms each), "
                + String(format: "%.1f MB", Double(size.bytes) / 1_000_000)
        }
        return "tiny covers: \(items) items, on one thread; " + ([read] + parts).joined(separator: "; ")
            + "; from small files \(sources.small), large files \(sources.large), not on disk \(sources.missing), did not decode \(sources.failed)"
    }

    /// The cover IDs to measure: for each Cover Flow item (`coverFlowAlbums`, playlists too), its
    /// small cover and its large one (either may be nil). Empty when Cover Flow has no items.
    public static func items(in state: AppState) -> [(small: String?, large: String?)] {
        let small = state.albumCovers, large = state.albumLargeCovers
        return state.coverFlowAlbums.map { (small[$0.id], large[$0.id]) }
    }

    /// The measure waits until the library is read: signed in, the lists in, Cover Flow has items.
    public static func ready(_ state: AppState) -> Bool {
        state.signedIn && state.playlistsLoaded && !state.coverFlowAlbums.isEmpty
    }
}
