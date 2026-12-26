/// #1312 (Jason's BUILD OK 17:29 JST 12-24, spec design-review/iphone-cx/about-remake): the
/// iPhone About's Songs, Albums and Playlists rows. Each is the number of rows that its own list
/// screen shows now (its item rows), read from the state only: no read starts, nothing is stored. A list that is
/// not read yet has no number (nil), and its row shows no value (CTO 12-24).
public struct AboutCounts: Equatable, Sendable {
    public var songs: Int?, albums: Int?, playlists: Int?

    public init(songs: Int?, albums: Int?, playlists: Int?) {
        (self.songs, self.albums, self.playlists) = (songs, albums, playlists)
    }

    /// The kind of item that a count counts.
    public enum Item: Sendable { case song, album, playlist }

    /// CTO 12-24: only the item rows of a list count (songs, albums, playlists). A row that is no
    /// item, such as a Shuffle row, never adds one. Today the three lists hold item rows only;
    /// this keeps the number right if one gets another row. Favorite Songs is a playlist row on
    /// the Playlists screen, so it counts as a playlist, as the screen shows it.
    public static func items(_ rows: [Row], _ item: Item) -> Int {
        rows.filter { row in
            switch (row, item) {
            case (.track, .song), (.album, .album), (.playlist, .playlist): true
            default: false
            }
        }.count
    }
}

extension AppState {
    /// The counts for About: the Songs row's list (`shuffleTarget`, as the main menu's Songs row
    /// opens it), Albums, and Playlists, each as its screen's rows (`rows(for:)`).
    public var aboutCounts: AboutCounts {
        func count(_ screen: Screen, _ item: AboutCounts.Item) -> Int? {
            isLoaded(screen) ? AboutCounts.items(rows(for: Frame(screen: screen)), item) : nil
        }
        return AboutCounts(songs: count(.tracks(playlist: shuffleTarget), .song), albums: count(.albums, .album),
                           playlists: count(.playlists, .playlist))
    }

    /// #1312, #1360: the founder look on About (the gold line, no Wheel row): the phone, and the
    /// answer About took when it opened (`aboutFounder`), so the look never changes while About
    /// shows. Tests and snapshots force it with `founderEditionOn`. Nothing is stored and no
    /// server field exists for it.
    public var founderEdition: Bool { Self.founderEditionOn ?? (features.founderEdition && aboutFounder) }

    /// A test's override of `Features.founderEdition`.
    @TaskLocal public static var founderEditionOn: Bool?
}
