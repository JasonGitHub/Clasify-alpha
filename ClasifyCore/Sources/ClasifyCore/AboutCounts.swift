/// #1312 (Jason's BUILD OK 17:29 JST 12-24, spec design-review/iphone-cx/about-remake): the
/// iPhone About's Songs, Albums and Playlists rows. Each is the number of rows that its own list
/// screen shows now, read from the state only: no read starts, nothing is stored. A list that is
/// not read yet has no number (nil), and its row shows no value (CTO 12-24).
public struct AboutCounts: Equatable, Sendable {
    public var songs: Int?, albums: Int?, playlists: Int?

    public init(songs: Int?, albums: Int?, playlists: Int?) {
        (self.songs, self.albums, self.playlists) = (songs, albums, playlists)
    }
}

extension AppState {
    /// The counts for About: the Songs row's list (`shuffleTarget`, as the main menu's Songs row
    /// opens it), Albums, and Playlists, each as its screen's rows (`rows(for:)`).
    public var aboutCounts: AboutCounts {
        func count(_ screen: Screen) -> Int? {
            isLoaded(screen) ? rows(for: Frame(screen: screen)).count : nil
        }
        return AboutCounts(songs: count(.tracks(playlist: shuffleTarget)), albums: count(.albums), playlists: count(.playlists))
    }

    /// #1312: the founder look on About (the gold line, no Wheel row). Who is a founder is not
    /// decided (Jason), so `Features.founderEdition` is off for everyone; tests and snapshots turn
    /// it on with `founderEditionOn`. Nothing is stored and no server field exists for it.
    public var founderEdition: Bool { Self.founderEditionOn ?? features.founderEdition }

    /// A test's override of `Features.founderEdition`.
    @TaskLocal public static var founderEditionOn: Bool?
}
