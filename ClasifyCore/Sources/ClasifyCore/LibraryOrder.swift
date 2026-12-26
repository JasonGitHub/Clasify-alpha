/// The order of the Songs list and of each artist's songs (card BN), as places in the library
/// read's songs. Each library read has its own, so a list and its songs always come from the
/// same read, and a new read starts with nothing. Memory only. #1425: the sort keys of every
/// library song are made once, at the first ask, and each order once, all off the main thread;
/// asks at once share the work. Before, each open of Songs or an artist and each play from one
/// made them again on the main actor (11.6 ms at 148 songs on Jason's phone).
@MainActor
public final class LibraryOrder {
    private let make: @Sendable () -> [Track]
    private lazy var keys = Task.detached(priority: .userInitiated) { [make] in MergedSongs.placed(make()) }
    private var orders: [String?: Task<[Int], Never>] = [:]

    /// `make`: one key per library song, in the read's order. Only the fields that the orders read
    /// count: title, artist, album, disc and number.
    public init(keys make: @escaping @Sendable () -> [Track]) { self.make = make }

    /// All songs, in `Track.titleOrder`.
    public func titles() async -> [Int] { await order(nil) { Track.titleOrder($0) } }

    /// The songs whose artist or album artist is `name`, in `Track.artistOrder`.
    public func artist(_ name: String) async -> [Int] {
        await order(name) { keys in Track.artistOrder(keys.filter { $0.artist == name || $0.album?.artist == name }) }
    }

    /// The kept or running order of `list` (nil: all songs), or else a new one.
    private func order(_ list: String?, _ sort: @escaping @Sendable ([Track]) -> [Track]) async -> [Int] {
        if let kept = orders[list] { return await kept.value }
        let order = Task.detached(priority: .userInitiated) { [keys] in sort(await keys.value).compactMap { Int($0.id) } }
        orders[list] = order
        return await order.value
    }
}
