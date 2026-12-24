import Testing
@testable import ClasifyCore

/// CLA-308 part 1: which small copies Cover Flow's covers get, and in what order.
@Suite struct CoverFlowTinyTests {
    /// Five albums A-E: A small + large, B small, C none, D small, E the same small cover as A.
    func state(sel: Int) -> AppState {
        var s = withCoverFlow(["A", "B", "C", "D", "E"])
        let covers: [(String?, String?)] = [("a", "A"), ("b", nil), (nil, nil), ("d", nil), ("a", nil)]
        for (i, c) in covers.enumerated() {
            s.library[0].tracks[i].coverID = c.0
            s.library[0].tracks[i].largeCoverID = c.1
        }
        s.stack.append(Frame(screen: .coverFlow))
        s.stack[s.stack.count - 1].sel = sel
        return s
    }

    @Test func theCopyIsKeptUnderTheSmallCoverElseTheLargeOne() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCopyIsKeptUnderTheSmallCoverElseTheLargeOne") }

        #expect(CoverFlowTiny.key(small: "a", large: "A") == "a")
        #expect(CoverFlowTiny.key(small: nil, large: "B") == "B")
        #expect(CoverFlowTiny.key(small: nil, large: nil) == nil)
        #expect(CoverFlowTiny.side == 128)
    }

    /// One copy per key; an album with no cover gets none (today's notes square); the files to
    /// read are the small one, then the large one.
    @Test func everyItemWithACoverGetsOneCopy() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) everyItemWithACoverGetsOneCopy") }

        let items = CoverFlowTiny.items(in: state(sel: 0))
        #expect(items == [
            .init(key: "a", sources: ["a", "A"]),
            .init(key: "b", sources: ["b"]),
            .init(key: "d", sources: ["d"]),
        ])
    }

    /// The copies nearest the selected item come first, then outward, the earlier one at a tie.
    @Test func theNearestCopiesComeFirst() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theNearestCopiesComeFirst") }

        #expect(CoverFlowTiny.items(in: state(sel: 3)).map(\.key) == ["d", "b", "a"])
        #expect(CoverFlowTiny.items(in: state(sel: 1)).map(\.key) == ["b", "a", "d"])
    }

    /// Tiny on disk: a first run fetches each item's first file, the nearest first.
    @Test func theFetchAsksEachItemsFirstFileNearestFirst() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFetchAsksEachItemsFirstFileNearestFirst") }

        #expect(CoverFlowTiny.fetchIDs(in: state(sel: 0)) == ["a", "b", "d"])
        #expect(CoverFlowTiny.fetchIDs(in: state(sel: 3)) == ["d", "b", "a"])
    }

    /// The phone draws the small copies; the Mac does not.
    @Test func onlyThePhoneHasTheSmallCopies() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyThePhoneHasTheSmallCopies") }

        #expect(Features(.phone).coverFlowTiny)
        #expect(!Features(.mac).coverFlowTiny)
        #expect(!Features(.macStore).coverFlowTiny)
    }
}

/// CTO review of #983: when the small copies are built, and no warning loop.
@Suite struct CoverFlowTinyBuildsTests {
    @Test func aBuildWaitsUntilTheCountHoldsAndRunsOncePerCount() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aBuildWaitsUntilTheCountHoldsAndRunsOncePerCount") }

        var b = CoverFlowTiny.Builds()
        func tick(_ count: Int, _ now: Double, _ building: Bool = false) -> Bool { b.tick(count: count, now: now, building: building) }
        func warn() -> String? { b.memoryWarning() }
        #expect(!tick(500, 0, false))
        #expect(!tick(600, 5, false))  // the count moved: wait again
        #expect(!tick(600, 14, false))
        #expect(tick(600, 15, false))
        #expect(!tick(600, 16, false))  // once for this count
        #expect(!tick(610, 20, false))
        #expect(!tick(610, 31, true))  // one build at a time
        #expect(tick(610, 32, false))
    }

    @Test func afterAWarningNoTimerRebuildsOnlyTheNextVisitOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) afterAWarningNoTimerRebuildsOnlyTheNextVisitOnce") }

        var b = CoverFlowTiny.Builds()
        func tick(_ count: Int, _ now: Double, _ building: Bool = false) -> Bool { b.tick(count: count, now: now, building: building) }
        func warn() -> String? { b.memoryWarning() }
        #expect(tick(600, 0, false) == false)
        #expect(tick(600, 10, false))
        #expect(warn() == nil)
        #expect(!b.on && !b.off)
        // However long the count holds, no rebuild by time.
        for t in stride(from: 11.0, through: 600, by: 10) { #expect(!tick(600, t, false)) }
        b.visit()  // Cover Flow opens, or the app comes back
        #expect(b.on && tick(600, 601, false))
        #expect(!tick(600, 602, false))
        b.visit()  // another visit with no warning builds nothing new
        #expect(!tick(600, 603, false))
    }

    @Test func aSecondWarningTurnsTheCopiesOffUntilTheNextLaunch() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSecondWarningTurnsTheCopiesOffUntilTheNextLaunch") }

        var b = CoverFlowTiny.Builds()
        func tick(_ count: Int, _ now: Double, _ building: Bool = false) -> Bool { b.tick(count: count, now: now, building: building) }
        func warn() -> String? { b.memoryWarning() }
        #expect(!tick(600, 0, false) && tick(600, 10, false))
        #expect(warn() == nil)
        b.visit()
        #expect(tick(600, 20, false))
        #expect(warn() == CoverFlowTiny.Builds.offLine)
        b.visit()
        #expect(b.off && !b.on && !tick(600, 100, false))
        #expect(!tick(700, 200, false))
    }

    /// Tiny on disk plan, way A (Jason 15:34 JST 12-19): his build 139 log built the copies 10 s
    /// after the All list came in. The first build of a launch starts at once when the lists
    /// are whole; a later change of the list still waits the hold.
    @Test func theFirstBuildStartsAtOnceWhenTheListsAreWhole() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFirstBuildStartsAtOnceWhenTheListsAreWhole") }

        var b = CoverFlowTiny.Builds()
        func tick(_ count: Int, _ now: Double, building: Bool = false, complete: Bool = true) -> Bool {
            b.tick(count: count, now: now, building: building, complete: complete)
        }
        #expect(!tick(500, 0, complete: false))  // not whole yet: waits as before
        #expect(tick(600, 1))  // whole: at once
        #expect(!tick(600, 2))  // once for this count
        #expect(!tick(610, 3))  // a later change waits
        #expect(!tick(610, 12.9))
        #expect(tick(610, 13))
        var busy = CoverFlowTiny.Builds()
        func busyTick(_ now: Double, building: Bool) -> Bool { busy.tick(count: 600, now: now, building: building, complete: true) }
        #expect(!busyTick(0, building: true))  // one build at a time
        #expect(busyTick(0.5, building: false))
    }

    /// Whole: the playlist list is in, and the All list too when the albums take it in.
    @Test func theListsAreWholeWithThePlaylistListAndTheAllList() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theListsAreWholeWithThePlaylistListAndTheAllList") }

        var s = mainMenu()
        s.words = .appleMusic
        s.songsScope = .all
        s.playlistsLoaded = false
        s.loadedTracks = []
        #expect(!CoverFlowTiny.listsComplete(s))
        s.playlistsLoaded = true
        #expect(!CoverFlowTiny.listsComplete(s))  // the album list is still read
        s.loadedTracks.insert(s.albumsList)
        #expect(!CoverFlowTiny.listsComplete(s))  // the All list is still read
        s.loadedTracks.insert(Playlist.allSongsID)
        #expect(CoverFlowTiny.listsComplete(s))
        s.loadedTracks = []
        s.songsScope = .libraryOnly
        #expect(!CoverFlowTiny.listsComplete(s))  // Library Only: the album list is still read
        s.loadedTracks.insert(s.albumsList)
        #expect(CoverFlowTiny.listsComplete(s))  // Library Only: no All list in the albums
    }

    /// Copies that come in redraw at once; during a glide at most every 100 ms, the rest at the
    /// app's tick (before: only at the glide's end).
    @Test func newCopiesRedrawDuringAGlideAtMostEvery100ms() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) newCopiesRedrawDuringAGlideAtMostEvery100ms") }

        var r = CoverFlowTiny.Redraws()
        func added(_ now: Double, _ gliding: Bool) -> Bool { r.added(now: now, gliding: gliding) }
        func flush(_ now: Double, _ gliding: Bool) -> Bool { r.flush(now: now, gliding: gliding) }
        #expect(added(0, false))
        #expect(added(0.01, false))  // not gliding: always at once
        #expect(added(1, true))
        #expect(!added(1.05, true))  // held
        #expect(!flush(1.08, true))
        #expect(flush(1.1, true))  // 100 ms on: drawn while it glides
        #expect(!flush(1.5, true))  // nothing held
        #expect(!added(1.15, true))
        #expect(flush(1.16, false))  // the glide ended
    }

    /// Tiny on disk: cover files that came to disk (a first run's fetch) start a build of their
    /// copies at the next tick, once.
    @Test func filesThatCameStartABuildOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) filesThatCameStartABuildOnce") }

        var b = CoverFlowTiny.Builds()
        func tick(_ now: Double) -> Bool { b.tick(count: 600, now: now, building: false) }
        #expect(!tick(0))
        #expect(tick(10))
        #expect(!tick(20))
        b.filesCame()
        #expect(tick(21))
        #expect(!tick(22))
    }

    @Test func theFetchLineHasCountsSizeAndTime() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFetchLineHasCountsSizeAndTime") }

        let kept = OfflineCovers.Kept(onDisk: 113, fetched: 486, failed: 2, bytes: 9_800_000)
        #expect(CoverFlowTiny.fetchLine(asked: 601, kept: kept, seconds: 41.23)
            == "cover flow small files: asked 601, on disk 113, fetched 486, failed 2, 9.8 MB, 41.2 s")
        var left = kept
        left.left = 5
        #expect(CoverFlowTiny.fetchLine(asked: 601, kept: left, seconds: 3).hasSuffix("3.0 s, left 5"))
    }

    @Test func theSignatureChangesWhenOnlyACoverChanges() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSignatureChangesWhenOnlyACoverChanges") }

        let a = CoverFlowTiny.signature(count: 3, small: ["x": "1", "y": "2"], large: [:])
        #expect(a == CoverFlowTiny.signature(count: 3, small: ["y": "2", "x": "1"], large: [:]))
        #expect(a != CoverFlowTiny.signature(count: 3, small: ["x": "1", "y": "2", "z": "3"], large: [:]))  // a cover came
        #expect(a != CoverFlowTiny.signature(count: 3, small: ["x": "1", "y": "9"], large: [:]))  // a cover changed
        #expect(a != CoverFlowTiny.signature(count: 3, small: ["x": "1", "y": "2"], large: ["x": "L"]))
    }

    /// Codex on #983: the phone reads the signature again when `albumListsGeneration` changes.
    /// It changes with every input of the Cover Flow list, the Songs setting included (Library
    /// Only -> All can change the covers with the same library and the same count), and not on
    /// a step through the list or on a copy of the state.
    @Test func theListsGenerationFollowsEveryInputOfTheCovers() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theListsGenerationFollowsEveryInputOfTheCovers") }

        var s = CoverFlowTinyTests().state(sel: 0)
        _ = s.coverFlowAlbums
        let start = s.albumListsGeneration
        s.stack[s.stack.count - 1].sel = 2
        let copy = s
        #expect(s.albumListsGeneration == start && copy.albumListsGeneration == start)
        var seen = [start]
        func changed(_ s: AppState) -> Bool {
            defer { seen.append(s.albumListsGeneration) }
            return !seen.contains(s.albumListsGeneration)
        }
        s.songsScope = .libraryOnly
        #expect(changed(s))
        s.songsScope = .all
        #expect(changed(s))
        s.coverFlowShows = .albumsOnly
        #expect(changed(s))
        s.library[0].tracks[0].coverID = "new"
        #expect(changed(s))
        s.artistsLoaded = true
        #expect(changed(s))
    }

    /// CTO: the signature's cost on Jason's library size (~1,150 albums, ~9,000 songs). It walks
    /// the songs for the cover IDs: ~24 ms in a Linux release build, ~30 ms in debug. So the phone
    /// reads it only when the album lists' inputs changed (`albumListsGeneration`), not on a timer.
    @Test func theSignatureOnALargeLibraryIsTimed() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSignatureOnALargeLibraryIsTimed") }

        var s = mainMenu()
        let tracks = (0..<9200).map { i in
            Track(id: "t\(i)", title: "t", artist: "a", duration: 100, coverID: "c\(i / 8)",
                  album: Album(id: "spotify:album:\(i / 8)", name: "Album \(i / 8)"), largeCoverID: "L\(i / 8)")
        }
        s.library = [Playlist(id: Playlist.likedSongsID, name: "Liked Songs", tracks: tracks)]
        s.loadedTracks = [Playlist.likedSongsID]
        let clock = ContinuousClock()
        var value = 0
        let took = clock.measure {
            value = CoverFlowTiny.signature(count: s.coverFlowAlbums.count, small: s.albumCovers, large: s.albumLargeCovers)
        }
        print("CLA-308 part 1: signature for \(s.coverFlowAlbums.count) albums, \(tracks.count) songs took \(took)")
        #expect(value != 0 && s.coverFlowAlbums.count == 1150)
    }
}

