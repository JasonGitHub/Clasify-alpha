import Foundation
import Synchronization
import Testing
@testable import ClasifyCore

/// #1425: the sort keys of the library's songs are made once per library read, off the main
/// thread, and give the same orders as before.
@MainActor
struct LibraryOrderTests {
    /// Counts the makes of the keys.
    final class Makes: Sendable {
        private let count = Mutex(0)
        func make() -> [Track] {
            count.withLock { $0 += 1 }
            return LibraryOrderTests.songs
        }
        var all: Int { count.withLock { $0 } }
    }

    /// 1,000 of `SortKeyTests`' songs, by 40 artists, some on another artist's album.
    nonisolated static let songs: [Track] = SortKeyTests.songs.prefix(1_000).enumerated().map { i, song in
        var song = song
        song.artist = "Artist \(i % 40)"
        song.album?.artist = "Artist \(i % 9)"
        return song
    }

    /// A mark on the main queue. Unchecked: the key is never changed, and Dispatch locks its table
    /// (on the Mac the key is `Sendable` itself; on Linux it does not say so).
    struct Mark: @unchecked Sendable { let key = DispatchSpecificKey<Bool>() }

    /// The wheel and the screen need the main actor while the keys are made. The main actor runs on
    /// the main queue, so a mark on that queue tells where the make runs. (`Thread.isMainThread`
    /// tells nothing here: on Linux the main actor does not run on the main thread.)
    @Test func theKeysAreNotMadeOnTheMainActor() async {
        let mark = Mark()
        DispatchQueue.main.setSpecific(key: mark.key, value: true)
        defer { DispatchQueue.main.setSpecific(key: mark.key, value: nil) }
        let onMain = Mutex<[Bool]>([])
        #expect(DispatchQueue.getSpecific(key: mark.key) == true)  // this test runs on the main actor
        let order = LibraryOrder {
            onMain.withLock { $0.append(DispatchQueue.getSpecific(key: mark.key) == true) }
            return []
        }
        _ = await order.titles()
        #expect(onMain.withLock { $0 } == [false])
    }

    @Test func theKeysAreMadeOnceForAllListsOfOneRead() async {
        let makes = Makes(), order = LibraryOrder { makes.make() }
        async let songs = order.titles()
        async let artist = order.artist("Artist 1")
        _ = await (songs, artist)
        _ = await order.titles()
        _ = await order.artist("Artist 2")
        #expect(makes.all == 1)
    }

    @Test func aNewLibraryReadMakesItsOwnKeys() async {
        let old = LibraryOrder { [Track(id: "", title: "B", artist: "x", duration: 1), Track(id: "", title: "A", artist: "x", duration: 1)] }
        let new = LibraryOrder { [Track(id: "", title: "A", artist: "x", duration: 1), Track(id: "", title: "B", artist: "x", duration: 1)] }
        #expect(await old.titles() == [1, 0])
        #expect(await new.titles() == [0, 1])
    }

    /// The orders as `AppleMusicReads.order` made them before.
    @Test func theOrdersAreTheSameAsBefore() async {
        let order = LibraryOrder { Self.songs }
        let keys = Self.songs.enumerated().map { place, song in
            var key = song
            key.id = String(place)
            return key
        }
        for _ in 0..<2 {  // the kept ones too
            #expect(await order.titles() == Track.titleOrder(keys).compactMap { Int($0.id) })
            for name in ["Artist 1", "Artist 20"] {
                let mine = keys.filter { $0.artist == name || $0.album?.artist == name }
                #expect(!mine.isEmpty)
                #expect(await order.artist(name) == Track.artistOrder(mine).compactMap { Int($0.id) })
            }
            #expect(await order.artist("Nobody") == [])
        }
    }
}
