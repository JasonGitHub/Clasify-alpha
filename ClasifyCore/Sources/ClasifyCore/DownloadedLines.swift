/// CLA-365 way A (log only, Jason "Sure" 12-17): does the iPhone see which library songs are
/// downloaded, and what does a song with no network show? The play-log lines and the rules for
/// when the downloaded-only read runs. Numbers and fixed words only: no IDs, no names.
public enum DownloadedLines {
    /// How the downloaded-only read ended.
    public enum Result: String, Sendable { case ok, failed, timedOut = "timed out" }
    /// Where the song's cover was at the moment the song came on screen.
    public enum Cover: String, Sendable { case memory, disk, noCover = "none" }
    /// Why the read ran.
    public enum Why: String, Sendable { case launch, noNetwork = "no network" }

    /// The read gives up after this; its line then says "timed out".
    public static let timeout = Duration.seconds(10)

    /// "downloaded: songs 12, albums 2, playlists 0, read 340 ms, ok, why launch, network
    /// satisfied". A count the read did not give is "-".
    public static func counts(songs: Int?, albums: Int?, playlists: Int?, ms: Int, result: Result,
                              why: Why, network: Bool?) -> String {
        ""
    }

    /// "downloaded: song with no network, downloaded yes, cover disk". `downloaded` is nil
    /// before a read gave the set ("unknown").
    public static func song(downloaded: Bool?, cover: Cover) -> String {
        ""
    }

    /// When the read and the song line run. The read: once at launch, and once each time the
    /// path goes from satisfied to unsatisfied. The song line: each new song on screen while the
    /// path is unsatisfied.
    public struct Gate: Sendable {
        private var launched = false
        private var satisfied: Bool?
        private var lastSong: String?

        public init() {}

        /// True once: the launch read.
        public mutating func launch() -> Bool { false }

        /// True when the path goes from satisfied to unsatisfied. The first path is no change.
        public mutating func path(satisfied now: Bool) -> Bool { false }

        /// True for a new song on screen (`AppState.current`) while the path is unsatisfied.
        /// An unknown path gives no line.
        public mutating func song(_ track: String?, satisfied: Bool?) -> Bool { false }
    }
}
