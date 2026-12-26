/// The order of the Songs list and of each artist's songs (card BN), as places in the library
/// read's songs. Each library read has its own, so a list and its songs always come from the
/// same read, and a new read starts with nothing. Memory only. #1425: the sort keys of every
/// library song were made again on the main actor at each open of Songs or an artist and at each
/// play from one (11.6 ms at 148 songs on Jason's phone).
@MainActor
public final class LibraryOrder {
    private let make: @Sendable () -> [Track]

    /// `make`: one key per library song, in the read's order. Only the fields that the orders read
    /// count: title, artist, album, disc and number.
    public init(keys make: @escaping @Sendable () -> [Track]) { self.make = make }

    /// All songs, in `Track.titleOrder`.
    public func titles() async -> [Int] { MergedSongs.titleOrder(make()) }

    /// The songs whose artist or album artist is `name`, in `Track.artistOrder`.
    public func artist(_ name: String) async -> [Int] { Self.artistOrder(name, MergedSongs.placed(make())) }

    private nonisolated static func artistOrder(_ name: String, _ keys: [Track]) -> [Int] {
        Track.artistOrder(keys.filter { $0.artist == name || $0.album?.artist == name }).compactMap { Int($0.id) }
    }
}
