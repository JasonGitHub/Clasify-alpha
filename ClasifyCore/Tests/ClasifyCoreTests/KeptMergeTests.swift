import Testing

@testable import ClasifyCore

/// Song-start stall (build 139): the player rebuilt the merged All list and its keys on the
/// main actor for every play from an outside artist (~70-90 ms, one push lost 84 ms). The
/// merge is now kept for its generation, and every forget of a read it came from starts a
/// new one.
@MainActor @Suite struct KeptMergeTests {
    /// A build that counts its runs and can be held until the test lets it end.
    @MainActor final class Builds {
        var runs = 0
        var fails = false
        var held: CheckedContinuation<Void, Never>?
        var hold = false

        func build() async throws -> [String] {
            runs += 1
            let run = runs
            if hold { await withCheckedContinuation { held = $0 } } else { await Task.yield() }
            if fails { throw Failed() }
            return ["run \(run)"]
        }

        func letGo() { held?.resume(); held = nil }
    }

    struct Failed: Error {}

    @Test func aSecondAskInTheSameGenerationBuildsNothing() async throws {
        let merge = KeptMerge<[String]>(), builds = Builds()
        let first = try await merge.value { try await builds.build() }
        let second = try await merge.value { try await builds.build() }
        #expect(first.value == ["run 1"] && !first.kept)
        #expect(second.value == ["run 1"] && second.kept)
        #expect(builds.runs == 1)
    }

    @Test func asksAtOnceShareOneBuild() async throws {
        let merge = KeptMerge<[String]>(), builds = Builds()
        async let one = merge.value { try await builds.build() }
        async let two = merge.value { try await builds.build() }
        let (a, b) = try await (one, two)
        #expect(a.value == b.value && builds.runs == 1)
    }

    @Test func aBumpBuildsAgain() async throws {
        let merge = KeptMerge<[String]>(), builds = Builds()
        _ = try await merge.value { try await builds.build() }
        let before = merge.generation
        merge.bump()
        #expect(merge.generation == before + 1)
        let again = try await merge.value { try await builds.build() }
        #expect(again.value == ["run 2"] && !again.kept && builds.runs == 2)
    }

    /// A read forgotten while the merge runs: the waiters get that merge, but it is not kept,
    /// so the next ask builds from the new reads.
    @Test func aBumpWhileABuildRunsKeepsNothingStale() async throws {
        let merge = KeptMerge<[String]>(), builds = Builds()
        builds.hold = true
        let running = Task { try await merge.value { try await builds.build() } }
        while builds.held == nil { await Task.yield() }
        merge.bump()
        builds.hold = false
        builds.letGo()
        let old = try await running.value
        #expect(old.value == ["run 1"])
        let next = try await merge.value { try await builds.build() }
        #expect(next.value == ["run 2"] && !next.kept && builds.runs == 2)
    }

    /// Build 140 (14:43:59): a play while a playlist reread was in flight. The reread forgot
    /// the old reads first (the bump), so a merge that starts after it waits for the new reads
    /// (here: held) and is kept. Asks while it waits share it, and later asks build nothing.
    @Test func aMergeThatWaitsForARereadInFlightIsKept() async throws {
        let merge = KeptMerge<[String]>(), builds = Builds()
        _ = try await merge.value { try await builds.build() }
        merge.bump()  // the reread starts: the old playlist reads are forgotten
        builds.hold = true
        let waiting = Task { try await merge.value { try await builds.build() } }
        while builds.held == nil { await Task.yield() }
        let alsoWaiting = Task { try await merge.value { try await builds.build() } }
        await Task.yield()
        builds.hold = false
        builds.letGo()  // the reread ends
        let (a, b) = try await (waiting.value, alsoWaiting.value)
        #expect(a.value == ["run 2"] && !a.kept)
        #expect(b.value == ["run 2"] && b.kept)
        let later = try await merge.value { try await builds.build() }
        #expect(later.value == ["run 2"] && later.kept && builds.runs == 2)
    }

    /// Codex on #1063: a merge with a playlist that could not be read is used, not kept.
    @Test func aValueWithAMissingPartIsUsedButNotKept() async throws {
        let merge = KeptMerge<[String]>(), builds = Builds()
        let first = try await merge.value(keep: { _ in builds.runs > 1 }) { try await builds.build() }
        #expect(first.value == ["run 1"] && !first.kept)
        let second = try await merge.value(keep: { _ in builds.runs > 1 }) { try await builds.build() }
        #expect(second.value == ["run 2"] && !second.kept)
        let third = try await merge.value(keep: { _ in builds.runs > 1 }) { try await builds.build() }
        #expect(third.value == ["run 2"] && third.kept && builds.runs == 2)
    }

    @Test func aFailedBuildIsNotKept() async throws {
        let merge = KeptMerge<[String]>(), builds = Builds()
        builds.fails = true
        await #expect(throws: Failed.self) { try await merge.value { try await builds.build() } }
        builds.fails = false
        let next = try await merge.value { try await builds.build() }
        #expect(next.value == ["run 2"] && !next.kept)
    }
}

/// The pure parts of `AppleMusicReads.allSongs` and `outsideArtist`, out of the MusicKit code,
/// so the kept merge gives the same lists as the old inline code.
@Suite struct MergedSongsTests {
    struct Song: Equatable { let id: String }

    @Test func theLibraryComesFirstThenEachPlaylistsNewSongsOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLibraryComesFirstThenEachPlaylistsNewSongsOnce") }

        let library = [Song(id: "a"), Song(id: "b")]
        let playlists: [[Song]?] = [[Song(id: "b"), Song(id: "c")], nil, [Song(id: "c"), Song(id: "d"), Song(id: "a")]]
        let merged = MergedSongs.merge(library: library, playlists: playlists, id: \.id)
        #expect(merged.map(\.id) == ["a", "b", "c", "d"])
    }

    @Test func emptyInputsGiveAnEmptyList() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) emptyInputsGiveAnEmptyList") }

        #expect(MergedSongs.merge(library: [Song](), playlists: [], id: \.id).isEmpty)
        #expect(MergedSongs.merge(library: [Song](), playlists: [nil, []], id: \.id).isEmpty)
    }

    /// As the old code: a library list with the same ID twice keeps both.
    @Test func theLibraryListIsKeptAsItIs() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLibraryListIsKeptAsItIs") }

        let library = [Song(id: "a"), Song(id: "a")]
        let merged = MergedSongs.merge(library: library, playlists: [[Song(id: "a")]], id: \.id)
        #expect(merged.map(\.id) == ["a", "a"])
    }

    static func track(_ id: String, _ title: String, artist: String, album: String? = nil, albumArtist: String? = nil,
                      number: Int? = nil) -> Track {
        Track(id: "applemusic:song:" + id, title: title, artist: artist, duration: 100,
              album: album.map { Album(id: "applemusic:album:" + $0, name: $0, artist: albumArtist ?? artist) }, number: number)
    }

    static let keys = [
        track("1", "Zeta", artist: "Abel", album: "B side", number: 2),
        track("2", "alpha", artist: "Other", album: "Mix", albumArtist: "Abel"),
        track("3", "Beta", artist: "abel", album: "A side", number: 1),
        track("4", "Gamma", artist: "Someone"),
        track("5", "beta", artist: "Abel", album: "B side", number: 1),
        track("6", "Delta", artist: "Ábel"),
    ]

    /// The old inline title order: each key's ID set to its place, `Track.titleOrder`, back to places.
    @Test func theTitleOrderIsTheOldOne() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theTitleOrderIsTheOldOne") }

        let keys = Self.keys
        let old = Track.titleOrder(keys.enumerated().map { var k = $1; k.id = String($0); return k }).compactMap { Int($0.id) }
        #expect(MergedSongs.titleOrder(keys) == old)
    }

    /// The old inline `outsideArtist`: filter by artist or album artist, `Track.artistOrder`.
    @Test func theOutsideArtistPickIsTheOldOne() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theOutsideArtistPickIsTheOldOne") }

        let keys = Self.keys
        let ided = keys.enumerated().map { var k = $1; k.id = String($0); return k }
        let old = Track.artistOrder(ided.filter {
            Playlist.isOutsideArtist("Abel", $0.artist) || Playlist.isOutsideArtist("Abel", $0.album?.artist)
        }).compactMap { Int($0.id) }
        let picked = OutsideArtistPick.pick(name: "Abel", keys: keys)
        #expect(picked == old)
        #expect(Set(picked) == [0, 1, 2, 4, 5])
    }

    @Test func anArtistWithNoSongsPicksNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anArtistWithNoSongsPicksNothing") }

        #expect(OutsideArtistPick.pick(name: "Nobody", keys: Self.keys).isEmpty)
        #expect(OutsideArtistPick.pick(name: "Abel", keys: []).isEmpty)
    }
}
