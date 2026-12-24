/// CLA-200: how the Apple Music code knows the library playlist of favorited songs. Today it
/// matches the English name only, so in another language the list is not found (its name is
/// translated). One place for the match, so a later change (Jason's choice) is one change.
public enum FavoritesPlaylist {
    /// Apple Music's English name for the library playlist of favorited songs.
    public static let englishName = "Favorite Songs"

    /// The playlist with this name is the favorites list. Only the English name today.
    public static func matches(name: String) -> Bool { name == englishName }
}
