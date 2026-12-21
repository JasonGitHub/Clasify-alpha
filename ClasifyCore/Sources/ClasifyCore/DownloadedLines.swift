/// CLA-365 way A (log only, Jason "Sure" 12-17): does the iPhone see which library songs are
/// downloaded, and what does a song with no network show? The play-log lines and the rules for
/// when the downloaded-only read runs. Numbers and fixed words only: no IDs, no names.
public enum DownloadedLines {
    /// How the downloaded-only read ended.
    public enum Result: String, Sendable { case ok, failed, timedOut = "timed out" }
    /// Where the song's cover was at the moment the song came on screen.
    public enum Cover: String, Sendable { case memory, disk, noCover = "none" }
    /// Why the read ran.
    public enum Why: String, Sendable {
        case launch, noNetwork = "no network"
        /// CLA-365 PR B: a media library change notice; the app came back to the screen.
        case libraryChange = "library change", active = "app active"
        /// Codex on #1004: a new account session (`AppState.offlineSession`).
        case account = "account change"
        /// CLA-397: the Settings row Offline Mode went On with no downloaded set known.
        case offlineSetting = "offline mode on"
    }

    /// The read gives up after this; its line then says "timed out".
    public static let timeout = Duration.seconds(10)

    /// "downloaded: songs 12, albums 2, playlists 0, read 340 ms, ok, why launch, network
    /// satisfied". A count the read did not give is "-".
    public static func counts(songs: Int?, albums: Int?, playlists: Int?, ms: Int, result: Result,
                              why: Why, network: Bool?) -> String {
        func n(_ value: Int?) -> String { value.map(String.init) ?? "-" }
        let path = network.map { $0 ? "satisfied" : "unsatisfied" } ?? "unknown"
        return "downloaded: songs \(n(songs)), albums \(n(albums)), playlists \(n(playlists)), read \(ms) ms, "
            + "\(result.rawValue), why \(why.rawValue), network \(path)"
    }

    /// "downloaded: song with no network, downloaded yes, cover disk". `downloaded` is nil
    /// before a read gave the set ("unknown").
    public static func song(downloaded: Bool?, cover: Cover) -> String {
        let yes = downloaded.map { $0 ? "yes" : "no" } ?? "unknown"
        return "downloaded: song with no network, downloaded \(yes), cover \(cover.rawValue)"
    }

    /// CLA-365 PR B, the proof line: "downloaded: ids, songs 12, with a catalog ID 10, artists 3,
    /// artist names 4". `songs` is the count to hold against the Music app's Downloaded songs;
    /// `catalogIDs` how many of them a playlist row can match by its catalog ID.
    public static func ids(songs: Int, catalogIDs: Int, artists: Int?, artistNames: Int) -> String {
        "downloaded: ids, songs \(songs), with a catalog ID \(catalogIDs), artists \(artists.map(String.init) ?? "-"), "
            + "artist names \(artistNames)"
    }

    /// CLA-365 (CTO Q1): offline before the downloaded set is known, the lists show in full.
    public static func unknown(ms: Int) -> String { "offline: downloaded set unknown for \(ms) ms" }

    /// CLA-365 (CTO Q1): how long the phone was offline with no downloaded set. `tick` gives
    /// the time in ms once that ends: the set came, or the phone is online again.
    public struct UnknownClock: Sendable {
        private var since: Double?
        public init() {}
        public mutating func tick(offline: Bool, known: Bool, now: Double) -> Int? {
            if offline && !known {
                if since == nil { since = now }
                return nil
            }
            guard let start = since else { return nil }
            since = nil
            return Int(((now - start) * 1000).rounded())
        }
    }

    /// Codex on #1004: a downloaded read that ends just before the account check is cleared by
    /// `signOut()`, and one that ends after it is dropped by the session check. So a new account
    /// session reads again by itself, once its library is read. Before the launch read ran, the
    /// launch read reads the new account and this reads nothing.
    public struct SessionRead: Sendable {
        private var session: Int?
        private var due = false

        public init() {}

        /// True once per new session (two changes in a row give one read), when `ready`.
        public mutating func step(session now: Int, launchRan: Bool, ready: Bool) -> Bool {
            if session != now {
                if session != nil { due = launchRan }
                session = now
            }
            guard due, ready else { return false }
            due = false
            return true
        }
    }

    /// When the read and the song line run. The read: once at launch, and once each time the
    /// path goes from satisfied to unsatisfied. The song line: each new song on screen while the
    /// path is unsatisfied.
    public struct Gate: Sendable {
        private var launched = false
        private var satisfied: Bool?
        private var lastSong: String?
        private var setting: Bool?

        public init() {}

        /// The launch read waits until the Cover Flow count held this long (after the tiny cover
        /// measure), seconds.
        public static let launchHold = 15.0

        /// Whether the launch read may run, the count having held `heldFor` seconds. Build 131:
        /// with no network (`satisfied` false) it does not wait: offline, the app needs the
        /// downloaded set at once. An unknown path waits as with a network. CLA-397: nor with
        /// the Settings row Offline Mode On (`offline`, also a saved On at launch).
        public static func launchDue(heldFor seconds: Double, satisfied: Bool?, offline: Bool = false) -> Bool {
            offline || satisfied == false || seconds >= launchHold
        }

        /// CLA-397: true once when the Settings row Offline Mode goes from Off to On and no
        /// downloaded set is `known` (the launch read failed, or has not run: then `launchDue`
        /// starts it). The first value seen is no change: a saved On goes through `launchDue`.
        public mutating func settingOn(_ on: Bool, known: Bool) -> Bool {
            defer { setting = on }
            return on && setting == false && !known
        }

        /// True once: the launch read.
        public mutating func launch() -> Bool {
            defer { launched = true }
            return !launched
        }

        /// True when the path goes from satisfied to unsatisfied. The first path is no change.
        public mutating func path(satisfied now: Bool) -> Bool {
            defer { satisfied = now }
            return satisfied == true && !now
        }

        /// True for a new song on screen (`AppState.current`) while the path is unsatisfied.
        /// An unknown path gives no line.
        public mutating func song(_ track: String?, satisfied: Bool?) -> Bool {
            defer { lastSong = track }
            guard let track, track != lastSong else { return false }
            return satisfied == false
        }
    }
}
