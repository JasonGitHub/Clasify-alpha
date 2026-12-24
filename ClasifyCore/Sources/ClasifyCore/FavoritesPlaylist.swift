/// CLA-200: how the Apple Music code knows the library playlist of favorited songs. MusicKit
/// gives no mark for it, only its name, and the name is translated. Jason (08:12 JST 12-24)
/// OK'd Apple's own names for 12 languages, from Apple Support article 111118 ("Tap Playlists,
/// then tap ..."). Not proven on a device: that MusicKit returns exactly these names.
public enum FavoritesPlaylist {
    /// Apple Music's US English name for the library playlist of favorited songs.
    public static let englishName = "Favorite Songs"

    /// Every name of the list, exactly as Apple's page writes it.
    public static let names: [String] = [
        englishName,  // https://support.apple.com/en-us/111118
        "Favourite Songs",  // https://support.apple.com/en-gb/111118
        "お気に入りの曲",  // https://support.apple.com/ja-jp/111118
        "Lieblingstitel",  // https://support.apple.com/de-de/111118
        "Morceaux favoris",  // https://support.apple.com/fr-fr/111118
        "Canciones Favoritas",  // https://support.apple.com/es-es/111118
        "Brani preferiti",  // https://support.apple.com/it-it/111118
        "Músicas Favoritas",  // https://support.apple.com/pt-br/111118
        "Favoriete nummers",  // https://support.apple.com/nl-nl/111118
        "喜爱的歌曲",  // https://support.apple.com/zh-cn/111118
        "喜好歌曲",  // https://support.apple.com/zh-tw/111118
        "즐겨찾는 노래",  // https://support.apple.com/ko-kr/111118
    ]

    /// The playlist with this name is the favorites list: one of `names`, exactly (Swift's
    /// String equality: no case folding, no trim, no prefix), so a person's own playlist with
    /// a near name stays a normal playlist.
    public static func matches(name: String) -> Bool { names.contains(name) }

    /// The favorites list among the library playlists: the first that matches, in the order
    /// given (MusicKit's order). nil when none matches.
    public static func find<Items: Sequence>(_ items: Items, name: (Items.Element) -> String) -> Items.Element? {
        items.first { matches(name: name($0)) }
    }

    /// The library playlists without the favorites list (it shows as its own row, and stays
    /// out of the merged All list). Every playlist that matches is left out, as before.
    public static func withoutFavorites<Items: Sequence>(_ items: Items, name: (Items.Element) -> String) -> [Items.Element] {
        items.filter { !matches(name: name($0)) }
    }
}
