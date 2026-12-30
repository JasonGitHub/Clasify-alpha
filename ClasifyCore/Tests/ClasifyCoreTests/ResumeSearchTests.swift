import Testing
@testable import ClasifyCore

/// CLA-438: Play soon after a start waits for the last run's song, so its search must not wait for
/// covers or the network when a playlist on the phone has it.
@MainActor @Suite struct ResumeSearchTests {
    /// The start's reads, with a count of each. The playlist songs are the shared reads, as in the
    /// app. A read that is `held` answers only after `open()`.
    @MainActor final class Phone {
        struct Down: Error {}
        var library: String?, catalog: String?
        var libraryFails = false, catalogFails = false, catalogHeld = false
        var lists: [(id: String, songs: [String])] = []
        var heldLists: Set<String> = []
        private(set) var catalogAsks = 0, songReads: [String] = [], mostAtOnce = 0
        private var atOnce = 0
        private let songs = SharedReads<String, [String]>()
        private var waiting: [CheckedContinuation<Void, Never>] = [], isOpen = false

        func open() { isOpen = true; waiting.forEach { $0.resume() }; waiting = [] }
        func hold() async { if !isOpen { await withCheckedContinuation { waiting.append($0) } } }

        func read(_ id: String) async -> [String] {
            (try? await songs.value(id) {
                self.songReads.append(id)
                self.atOnce += 1
                self.mostAtOnce = max(self.mostAtOnce, self.atOnce)
                await Task.yield()
                if self.heldLists.contains(id) { await self.hold() }
                self.atOnce -= 1
                return self.lists.first { $0.id == id }?.songs ?? []
            }) ?? []
        }

        func search(_ song: String) -> ResumeSearch<String> {
            ResumeSearch(
                library: { if self.libraryFails { throw Down() }; return self.library },
                catalog: {
                    self.catalogAsks += 1
                    if self.catalogHeld { await self.hold() }
                    if self.catalogFails { throw Down() }
                    return self.catalog
                },
                playlists: { self.lists.map(\.id) },
                inPlaylist: { await self.read($0).first { $0 == song } },
                kept: {
                    for songs in await self.songs.values() where songs.contains(song) { return song }
                    return nil
                })
        }

        /// What `resumeSong` does for the setting All: the search, then the whole list, whose
        /// playlist list waits for its covers (`readPlaylists`, 2 s at most; here until `open()`).
        func resume(_ song: String) async -> String {
            switch await search(song).find() {
            case .byID: return "by ID"
            case .inPlaylist: return "in a playlist"
            case .none(let failed):
                await hold()
                for list in lists where await read(list.id).contains(song) { return "in its whole list" }
                return failed ? "failed" : "gone"
            }
        }

        /// The answer when it comes with no `open()`, else nil: the search still waits.
        func soon(_ song: String) async -> String? {
            var answer: String?
            let task = Task { answer = await self.resume(song) }
            for _ in 0..<2_000 where answer == nil { await Task.yield() }
            let early = answer
            open()
            await task.value
            return early
        }
    }

    /// Build 211: Play waited 1.5 s for a song that only a playlist has. Red on main's order.
    @Test func aPlaylistSongDoesNotWaitForThePlaylistCovers() async {
        let phone = Phone()
        phone.lists = [("a", ["1", "2"]), ("b", ["3"])]
        #expect(await phone.soon("3") == "in a playlist")
    }

    /// The catalog ask by ID is on the network, the playlist's songs are on the phone.
    @Test func aPlaylistSongDoesNotWaitForTheCatalog() async {
        let phone = Phone()
        phone.lists = [("a", ["1"]), ("b", ["3"])]
        phone.catalogHeld = true
        #expect(await phone.soon("3") == "in a playlist")
    }
}
