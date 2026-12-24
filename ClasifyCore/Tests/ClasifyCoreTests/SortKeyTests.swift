import Testing
@testable import ClasifyCore

/// Reads off main, PR 1 (plan builder2/reads-off-main): the name sorts make one key (one fold)
/// per item, where the compare with `nameOrder` made two at each compare (4 per compare in
/// `titleOrder`). Same orders as before, kept by the tests below.
@Suite struct SortKeyTests {
    /// Today's (before PR 1) `Track.titleOrder`, to compare with.
    static func oldTitleOrder(_ tracks: [Track]) -> [Track] {
        tracks.enumerated().sorted { a, b in
            let (x, y) = (a.element.title, b.element.title)
            if Playlist.nameOrder(x, y) { return true }
            if Playlist.nameOrder(y, x) { return false }
            return a.offset < b.offset
        }.map(\.element)
    }

    /// Today's (before PR 1) `Track.artistOrder`.
    static func oldArtistOrder(_ tracks: [Track]) -> [Track] {
        tracks.enumerated().sorted { a, b in
            let (x, y) = (a.element.album?.name ?? "", b.element.album?.name ?? "")
            if Playlist.nameOrder(x, y) { return true }
            if Playlist.nameOrder(y, x) { return false }
            let ka = (a.element.disc ?? 1, a.element.number ?? Int.max, a.offset)
            let kb = (b.element.disc ?? 1, b.element.number ?? Int.max, b.offset)
            return ka < kb
        }.map(\.element)
    }

    /// 10,000 made songs: accents, case, "The ", numbers and symbols, equal titles, no album.
    static let songs: [Track] = {
        let titles = ["Été", "ete", "The Blue", "the blue", "Blue", "1989", "#1", "Ångström", "angstrom", "Zoë", "zoe",
                      "The", "the end", "Aja", "", "Mañana", "Gold", "gold", "Ünder", "The The"]
        return (0..<10_000).map { i -> Track in
            let suffix: String = i % 3 == 0 ? "" : " \(i % 41)"
            let title: String = titles[i * 7 % titles.count] + suffix
            let albumName: String = titles[i % titles.count] + " \(i % 17)"
            let album: Album? = i % 13 == 0 ? nil : Album(id: "al\(i % 300)", name: albumName)
            let disc: Int? = i % 5 == 0 ? nil : i % 2 + 1
            let number: Int? = i % 7 == 0 ? nil : i % 23
            return Track(id: "t\(i)", title: title, artist: "a", duration: 100, album: album, disc: disc, number: number)
        }
    }()

    @Test func theTitleOrderFoldsEachTitleOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theTitleOrderFoldsEachTitleOnce") }

        let count = FoldCount()
        let ordered = Album.SortKey.$folds.withValue(count) { Track.titleOrder(Self.songs) }
        #expect(ordered.count == Self.songs.count)
        #expect(count.value <= Self.songs.count)  // before PR 1: 4 a compare, about 4 n log2 n
    }

    @Test func theArtistOrderFoldsEachAlbumNameOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theArtistOrderFoldsEachAlbumNameOnce") }

        let count = FoldCount()
        _ = Album.SortKey.$folds.withValue(count) { Track.artistOrder(Self.songs) }
        #expect(count.value <= Self.songs.count)
    }

    @Test func theTitleOrderIsTheSameAsBefore() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theTitleOrderIsTheSameAsBefore") }

        #expect(Track.titleOrder(Self.songs).map(\.id) == Self.oldTitleOrder(Self.songs).map(\.id))
        #expect(MergedSongs.titleOrder(Self.songs) == Self.oldTitleOrder(MergedSongs.placed(Self.songs)).compactMap { Int($0.id) })
    }

    @Test func theArtistOrderIsTheSameAsBefore() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theArtistOrderIsTheSameAsBefore") }

        #expect(Track.artistOrder(Self.songs).map(\.id) == Self.oldArtistOrder(Self.songs).map(\.id))
    }

    @Test func artistsAreInNameOrderAsBefore() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) artistsAreInNameOrderAsBefore") }

        let names = Self.songs.prefix(500).map { Playlist(id: $0.id, name: $0.title, tracks: []) }
        let old = names.enumerated().sorted { a, b in
            if Playlist.nameOrder(a.element.name, b.element.name) { return true }
            if Playlist.nameOrder(b.element.name, a.element.name) { return false }
            return a.offset < b.offset
        }.map(\.element.id)
        #expect(Playlist.byName(names, \.name).map(\.id) == old)
    }
}
