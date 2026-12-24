/// #1340 (log only): why Now Playing's cover takes no tap (`AppState.coverTapMiss`). The play
/// log line names the reason, and for an album that Cover Flow does not show, each step of
/// `coverFlowAlbumID(of:)` with what it found. Fixed words only: no names, no song, album or
/// cover IDs.
public enum CoverTapMiss: Equatable, Sendable {
    /// The service has no cover tap (`LibraryWords.coverOpensAlbum`: Spotify, On This Mac).
    case serviceHasNoTap
    /// The screens under Now Playing do not start at the main menu.
    case notFromMain
    /// The song has no album.
    case noAlbum
    /// The song's own album is not in Cover Flow, and no step found one that is.
    case notShown(Steps)

    /// What one step found: an album Cover Flow shows (`shown`; then the tap would work), one it
    /// does not show (`notShown`), none (`none`), or the step had nothing to look with (`noKey`:
    /// no album artist, or an album ID with no cover picture).
    public enum Step: String, Equatable, Sendable {
        case shown, notShown = "not shown", none, noKey = "no key"
    }

    /// The steps of `coverFlowAlbumID(of:)`, in its order, and two joins it does not try.
    public struct Steps: Equatable, Sendable {
        /// CLA-340: the library album's outside album (`libraryJoins`).
        public var library: Step
        /// Codex on #917: the entry that a moved or left album shows as, including the library
        /// album with the same title and cover picture (`coverFlowIndex(of:in:)`).
        public var moved: Step
        /// CLA-250: the album's name with the song's artist line (`nameArtistJoins`).
        public var nameArtist: Step
        /// Not tried today: the album's name with the song's album artist (a composer, "Various").
        public var albumArtist: Step
        /// Part of `moved` today: the library album with the same title and cover picture.
        public var titlePicture: Step

        public init(library: Step, moved: Step, nameArtist: Step, albumArtist: Step, titlePicture: Step) {
            self.library = library
            self.moved = moved
            self.nameArtist = nameArtist
            self.albumArtist = albumArtist
            self.titlePicture = titlePicture
        }
    }

    /// The play log line.
    public var line: String {
        switch self {
        case .serviceHasNoTap: return "cover tap: none, the service has no tap"
        case .notFromMain: return "cover tap: none, the screens under Now Playing do not start at the main menu"
        case .noAlbum: return "cover tap: none, the song has no album"
        case .notShown(let s):
            return "cover tap: none, own album not in Cover Flow; library join \(s.library.rawValue), moved entry \(s.moved.rawValue), "
                + "name+artist join \(s.nameArtist.rawValue); not tried: album artist join \(s.albumArtist.rawValue), "
                + "title+picture \(s.titlePicture.rawValue)"
        }
    }
}

/// #1340 (log only): one line per song that Now Playing shows with a cover that takes no tap.
/// The song's ID is kept in memory only, to tell the next song; it is never in the line.
public struct CoverTapMissLog: Sendable {
    private var lastSong: String?

    public init() {}

    /// The line to add for `state`, or nil: the albums list is not read yet, Now Playing shows
    /// no song, the cover takes the tap, or this song's line was added already.
    public mutating func line(for state: AppState) -> String? {
        // CTO on #1341: none while the albums list is unread (a restart's resumed song can come
        // first), or every step would say none and the song would get no true line later.
        guard state.loadedTracks.contains(state.albumsList), let song = state.current?.track, song != lastSong,
              let miss = state.coverTapMiss else { return nil }
        lastSong = song
        return miss.line
    }
}
