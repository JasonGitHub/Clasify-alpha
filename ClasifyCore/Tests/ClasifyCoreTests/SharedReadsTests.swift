import Testing

@testable import ClasifyCore

/// CLA-223: the merged Songs list's reads are shared by the Songs screen, the read-ahead and
/// the player, so a play start reads no playlist again.
@MainActor @Suite struct SharedReadsTests {
    /// A fake library: it counts the reads of each list. On the main actor, as `AppleMusicReads`.
    @MainActor final class FakeLibrary {
        var playlists = ["p1": ["a", "b"], "p2": ["b", "c"]]
        var reads: [String: Int] = [:]
        var fails: Set<String> = []

        func read(_ id: String) async throws -> [String] {
            reads[id, default: 0] += 1
            await Task.yield()  // ends on a later turn, so asks at once can share it
            if fails.contains(id) { throw Failed() }
            return id == "" ? playlists.keys.sorted() : playlists[id] ?? []
        }
    }

    struct Failed: Error {}

    /// As `AppleMusicReads.allSongs`: the playlist list, then each playlist's songs, each song once.
    @MainActor final class Merged {
        let library: FakeLibrary
        let lists = SharedReads<String, [String]>()
        let songs = SharedReads<String, [String]>()
        let merged = SharedReads<String, [String]>()

        init(_ library: FakeLibrary) { self.library = library }

        func allSongs() async throws -> [String] {
            try await merged.value("") {
                var all: [String] = []
                let ids = try await self.lists.value("") { try await self.library.read("") }
                for id in ids {
                    let songs = try await self.songs.value(id) { try await self.library.read(id) }
                    for song in songs where !all.contains(song) { all.append(song) }
                }
                return all
            }
        }
    }

    @Test func aSecondAskReadsNothingNew() async throws {
        let library = FakeLibrary(), reads = SharedReads<String, [String]>()
        let first = try await reads.value("p1") { try await library.read("p1") }
        let second = try await reads.value("p1") { try await library.read("p1") }
        #expect(first == ["a", "b"] && second == first)
        #expect(library.reads["p1"] == 1)
    }

    @Test func asksAtOnceShareOneRead() async throws {
        let library = FakeLibrary(), reads = SharedReads<String, [String]>()
        async let one = reads.value("p1") { try await library.read("p1") }
        async let two = reads.value("p1") { try await library.read("p1") }
        let (a, b) = try await (one, two)
        #expect(a == b && library.reads["p1"] == 1)
    }

    @Test func forgetReadsThatKeyAgainAndKeepsTheOthers() async throws {
        let library = FakeLibrary(), reads = SharedReads<String, [String]>()
        _ = try await reads.value("p1") { try await library.read("p1") }
        _ = try await reads.value("p2") { try await library.read("p2") }
        reads.forget("p1")
        _ = try await reads.value("p1") { try await library.read("p1") }
        _ = try await reads.value("p2") { try await library.read("p2") }
        #expect(library.reads["p1"] == 2 && library.reads["p2"] == 1)
        reads.forgetAll()
        _ = try await reads.value("p2") { try await library.read("p2") }
        #expect(library.reads["p2"] == 2)
    }

    /// Not Sendable, as MusicKit's `Playlist` in the macOS 15 SDK.
    final class Item { let id = "p1" }

    @Test func aReadCanKeepAValueThatIsNotSendable() async throws {
        let library = FakeLibrary(), reads = SharedReads<String, [String]>(), item = Item()
        let songs = try await reads.value(item.id) { try await library.read(item.id) }
        #expect(songs == ["a", "b"])
    }

    @Test func aFailedReadLeavesSoTheNextAskReadsAgain() async throws {
        let library = FakeLibrary(), reads = SharedReads<String, [String]>()
        library.fails = ["p1"]
        await #expect(throws: Failed.self) { try await reads.value("p1") { try await library.read("p1") } }
        library.fails = []
        let songs = try await reads.value("p1") { try await library.read("p1") }
        #expect(songs == ["a", "b"] && library.reads["p1"] == 2)
    }

    @Test func valuesGiveTheKeptReadsAndSkipFailedOnes() async throws {
        let library = FakeLibrary(), reads = SharedReads<String, [String]>()
        library.fails = ["p2"]
        _ = try await reads.value("p1") { try await library.read("p1") }
        _ = try? await reads.value("p2") { try await library.read("p2") }
        #expect(await reads.values() == [["a", "b"]])
        #expect(library.reads == ["p1": 1, "p2": 1])  // values() reads nothing
    }

    @Test func aSecondPlayStartReadsNoPlaylistAgain() async throws {
        let library = FakeLibrary(), model = Merged(library)
        let first = try await model.allSongs()  // the Songs screen or the read-ahead
        let second = try await model.allSongs()  // Shuffle Songs: the player's queue
        #expect(first == ["a", "b", "c"] && second == first)
        #expect(library.reads == ["": 1, "p1": 1, "p2": 1])
    }

    @Test func aRefreshOfOnePlaylistReadsOnlyThatPlaylistAgain() async throws {
        let library = FakeLibrary(), model = Merged(library)
        _ = try await model.allSongs()
        library.playlists["p2"] = ["c", "d"]  // a sync in the Music app
        model.songs.forget("p2")  // `AppleMusicReads.forgetPlaylist`
        model.merged.forgetAll()
        #expect(try await model.allSongs() == ["a", "b", "c", "d"])
        #expect(library.reads == ["": 1, "p1": 1, "p2": 2])
    }

    @Test func aRefreshOfThePlaylistListKeepsEachPlaylistsSongs() async throws {
        let library = FakeLibrary(), model = Merged(library)
        _ = try await model.allSongs()
        library.playlists["p3"] = ["e"]  // a new playlist
        model.lists.forgetAll()  // `AppleMusicReads.forgetPlaylists(songs: false)`
        model.merged.forgetAll()
        #expect(try await model.allSongs() == ["a", "b", "c", "e"])
        #expect(library.reads == ["": 2, "p1": 1, "p2": 1, "p3": 1])
    }

    /// CLA-274: a read that forgets its own key (a playlist with no name) gives its value to
    /// those that wait, but the next ask reads again.
    @Test func aReadThatForgetsItselfIsUsedOnceAndReadAgain() async throws {
        let library = FakeLibrary()
        let songs = SharedReads<String, [String]>()
        func ask() async throws -> [String] {
            try await songs.value("p1") {
                let read = try await library.read("p1")
                songs.forget("p1")  // not kept
                return read
            }
        }
        async let first = ask()
        async let second = ask()
        let (a, b) = try await (first, second)
        #expect(a == ["a", "b"] && b == ["a", "b"])
        #expect(library.reads["p1"] == 1)  // the two asks at once shared one read
        #expect(try await ask() == ["a", "b"])
        #expect(library.reads["p1"] == 2)  // the next ask read again
    }
}
