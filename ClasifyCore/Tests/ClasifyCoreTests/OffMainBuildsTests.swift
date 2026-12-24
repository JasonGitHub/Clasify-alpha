import Foundation
import Testing
@testable import ClasifyCore

/// Way A, PR 2 (plan builder2/reads-off-main): the All list's build runs off the main thread,
/// gives the same list as the main-thread merge did, and its guards keep old data out without
/// dropping a read's answer.
@MainActor
struct OffMainBuildsTests {
    /// A build that waits until its gate opens.
    private static func gate() -> (AsyncStream<Void>, AsyncStream<Void>.Continuation) {
        AsyncStream<Void>.makeStream()
    }

    /// Sync, so `Thread.isMainThread` is read outside an async context.
    nonisolated private static func onMainThread() -> Bool { Thread.isMainThread }

    private static func waitStarted(_ builds: OffMainBuilds<Int>, _ id: String, _ n: Int) async {
        while builds.startedCount(id) < n { await Task.yield() }
    }

    @Test func theBuildRunsOffTheMainThread() async {
        let builds = OffMainBuilds<Bool>()
        let onMain = await builds.run("a") { Self.onMainThread() }
        #expect(onMain == false)
    }

    @Test func anOlderBuildThatEndsLastGivesTheNewerResult() async {
        let builds = OffMainBuilds<Int>()
        let (first, openFirst) = Self.gate()
        let (second, openSecond) = Self.gate()
        let older = Task { await builds.run("a") { for await _ in first { break }; return 1 } }
        await Self.waitStarted(builds, "a", 1)
        let newer = Task { await builds.run("a") { for await _ in second { break }; return 2 } }
        await Self.waitStarted(builds, "a", 2)
        openSecond.finish()
        #expect(await newer.value == 2)
        openFirst.finish()
        // Its caller still gets an answer (a quiet read clears its token), with the newer data.
        #expect(await older.value == 2)
    }

    @Test func buildsOfOtherListsDoNotMix() async {
        let builds = OffMainBuilds<Int>()
        #expect(await builds.run("b") { 2 } == 2)
        #expect(await builds.run("a") { 1 } == 1)
    }

    @Test func aBuildThatEndsAfterALogOutGivesNil() async {
        let builds = OffMainBuilds<Int>()
        let (open, opener) = Self.gate()
        let old = Task { await builds.run("a") { for await _ in open { break }; return 1 } }
        await Self.waitStarted(builds, "a", 1)
        builds.reset()
        opener.finish()
        #expect(await old.value == nil)
        #expect(await builds.run("a") { 3 } == 3)  // the next build after the log out lands
    }

    @Test func aResultFromBeforeALogOutIsNotGivenAgain() async {
        let builds = OffMainBuilds<Int>()
        let (open, opener) = Self.gate()
        #expect(await builds.run("a") { 5 } == 5)
        let older = Task { await builds.run("a") { for await _ in open { break }; return 1 } }
        await Self.waitStarted(builds, "a", 2)
        builds.reset()
        let (late, openLate) = Self.gate()
        let after = Task { await builds.run("a") { for await _ in late { break }; return 7 } }
        await Self.waitStarted(builds, "a", 3)
        opener.finish()
        #expect(await older.value == nil)
        openLate.finish()
        #expect(await after.value == 7)
    }

    // MARK: - The All list's build

    private static func track(_ id: Int, _ title: String, album: String? = nil) -> Track {
        Track(id: "s\(id)", title: title, artist: "artist \(id % 5)", duration: 180,
              album: album.map { Album(id: $0, name: $0) })
    }

    @Test func theAllListIsTheMergeInTitleOrder() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theAllListIsTheMergeInTitleOrder") }

        let titles = ["The Zoo", "apple", "Été", "10 Songs", "2 Songs", "Banana", "apple", "Zebra"]
        let library = (0..<4).map { Self.track($0, titles[$0], album: "applemusic:album:\($0 % 2)") }
        let one = (2..<7).map { Self.track($0, titles[$0]) }  // s2, s3 again: kept once
        let two = (5..<8).map { Self.track($0, titles[$0]) }
        let built = MergedSongs.allSongs(library: library, playlists: [one, nil, two])
        // The main-thread steps of the read before this change.
        var all = library
        var seen = Set(all.map(\.id))
        for tracks in [one, nil, two].compactMap({ $0 }) {
            for track in tracks where seen.insert(track.id).inserted { all.append(track) }
        }
        #expect(built.tracks == Track.titleOrder(all))
        #expect(built.seen == 8)
        #expect(built.lines == [OutsideAlbum.countLine(all), LibraryJoin.countLine(all)])
        #expect(built.steps.songs == 8)
        #expect(built.steps.parts.map(\.name) == ["merge", "counts", "order"])
        #expect(built.steps.line.contains("(off main "))
    }
}
