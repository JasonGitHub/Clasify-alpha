import Testing
@testable import ClasifyCore

/// #1259 way B (the CTO's call; spec design-review/iphone-cx/sideways/album-opens/spec.md: "start
/// the read when an album rests in the middle"): an album that rests in the middle of the album
/// screen for `InnerStripPhysics.restRead` reads its songs before it opens, so an open most often
/// has the whole list at once. One early read at a time, once per album per session, online only.
@Suite struct InnerEarlyReadTests {
    /// The album screen at rest on album 0 since 100 (`InnerAlbumsTests.wide()`, 10 albums of
    /// one library song each).
    func strip() -> AppState { InnerAlbumsTests.wide() }

    func reads(_ fx: [Effect]) -> [String] {
        fx.compactMap { if case .fetchTracks(_, let id) = $0 { id } else { nil } }
    }

    /// The phone's beat: a `.tick` every 250 ms while one is due, from `from` to `to`; the lists read.
    func beats(_ s: inout AppState, from: Double, to: Double) -> [String] {
        var read: [String] = []
        var t = from
        while t <= to + 1e-9 {
            if s.tickDue(at: t) { read += reads(send(&s, .tick, now: t)) }
            t += 0.25
        }
        return read
    }

    func whole(_ s: AppState, _ id: String) -> [Track] {
        let album = s.album(id)
        return (0..<4).map { Track(id: "\(id)-\($0)", title: "s\($0)", artist: "a", duration: 100, album: album) }
    }

    @Test func anAlbumThatRestsInTheMiddleReadsItsSongsOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAlbumThatRestsInTheMiddleReadsItsSongsOnce") }

        var s = strip()
        let id = s.coverFlowAlbums[2].id
        send(&s, .flowTap(index: 2), now: 200)  // a glide to album 2
        #expect(beats(&s, from: 200, to: 200.75).isEmpty)  // the glide, then 0.3 s of rest
        #expect(beats(&s, from: 201, to: 203) == [id])
        #expect(s.inner.early?.list == id)
        #expect(beats(&s, from: 203.25, to: 205).isEmpty)  // once
    }

    @Test func aFlingPastAlbumsReadsOnlyTheOneWhereItStops() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFlingPastAlbumsReadsOnlyTheOneWhereItStops") }

        var s = strip()
        var read: [String] = []
        for (i, travel) in stride(from: 0.0, through: -5, by: -0.5).enumerated() {
            let t = 200 + 0.02 * Double(i)
            read += reads(send(&s, .flowDrag(travel: travel), now: t))
            if s.tickDue(at: t) { read += reads(send(&s, .tick, now: t)) }
        }
        send(&s, .flowLift(velocity: -6), now: 200.3)
        read += beats(&s, from: 200.3, to: 204)
        let stop = s.innerAlbum?.id ?? ""
        #expect(read == [stop] && s.innerIndex >= 3, "stopped on \(s.innerIndex)")
    }

    @Test func aRestWhileAReadRunsWaitsThenReadsTheNewMiddle() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aRestWhileAReadRunsWaitsThenReadsTheNewMiddle") }

        var s = strip()
        let two = s.coverFlowAlbums[2].id, three = s.coverFlowAlbums[3].id
        send(&s, .flowTap(index: 2), now: 200)
        #expect(beats(&s, from: 201, to: 201) == [two])
        let token = s.inner.early?.token ?? -1
        send(&s, .flowTap(index: 3), now: 201.5)
        #expect(beats(&s, from: 201.5, to: 204).isEmpty)  // the first read still runs
        send(&s, .tracksLoaded(token: token, playlist: two, tracks: whole(s, two)), now: 204.1)
        #expect(s.inner.early == nil && s.tracks(in: two).count == 4)  // a late answer still fills its list
        #expect(beats(&s, from: 204.25, to: 204.5) == [three])
    }

    @Test func anOpenDuringTheEarlyReadStartsNoSecondRead() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anOpenDuringTheEarlyReadStartsNoSecondRead") }

        var s = strip()
        let id = s.coverFlowAlbums[2].id
        send(&s, .flowTap(index: 2), now: 200)
        #expect(beats(&s, from: 201, to: 201) == [id])
        let token = s.inner.early?.token ?? -1
        let fx = send(&s, .flowTap(index: 2), now: 201.2)  // the middle one opens
        #expect(s.inner.open && reads(fx).isEmpty && s.inner.songs?.token == token)
        #expect(s.innerPage == .loading)
        send(&s, .tracksLoaded(token: token, playlist: id, tracks: whole(s, id)), now: 201.5)
        #expect(s.innerPage == .songs && s.tracks(in: id).count == 4 && s.inner.songs == nil && s.inner.early == nil)
    }

    @Test func anAlbumReadEarlyOpensWithItsWholeListAtOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAlbumReadEarlyOpensWithItsWholeListAtOnce") }

        var s = strip()
        let id = s.coverFlowAlbums[2].id
        send(&s, .flowTap(index: 2), now: 200)
        #expect(beats(&s, from: 201, to: 201) == [id])
        send(&s, .tracksLoaded(token: s.inner.early?.token ?? -1, playlist: id, tracks: whole(s, id)), now: 201.6)
        let fx = send(&s, .flowTap(index: 2), now: 202)
        #expect(s.inner.open && reads(fx).isEmpty && s.innerPage == .songs && s.tracks(in: id).count == 4)
    }

    @Test func aFailedEarlyReadIsNotTriedAgainButTheOpenReads() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedEarlyReadIsNotTriedAgainButTheOpenReads") }

        var s = strip()
        let id = s.coverFlowAlbums[2].id
        send(&s, .flowTap(index: 2), now: 200)
        #expect(beats(&s, from: 201, to: 201) == [id])
        send(&s, .tracksLoaded(token: s.inner.early?.token ?? -1, playlist: id, tracks: nil), now: 201.5)
        #expect(s.inner.early == nil && s.innerPage == .songs)  // nothing shows for it
        #expect(beats(&s, from: 201.75, to: 204).isEmpty)
        #expect(reads(send(&s, .flowTap(index: 2), now: 204.1)) == [id])
    }

    @Test func offlineNoAlbumReadsEarly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) offlineNoAlbumReadsEarly") }

        var s = strip()
        s.offlineBox.value.path = false  // no network, already known
        s.offlineBox.value.noNetwork = true
        send(&s, .flowTap(index: 2), now: 200)
        #expect(beats(&s, from: 200, to: 204).isEmpty)
    }

    @Test func anAlbumUnderTheFingerOrOpenReadsNothingEarly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAlbumUnderTheFingerOrOpenReadsNothingEarly") }

        var s = strip()
        send(&s, .flowDrag(travel: 0), now: 200)  // a finger rests on the strip
        #expect(beats(&s, from: 200, to: 202).isEmpty)
        send(&s, .flowLift(velocity: 0), now: 202)
        #expect(beats(&s, from: 202, to: 202.25).isEmpty && beats(&s, from: 202.5, to: 202.5) == [s.coverFlowAlbums[0].id])
    }
    // Codex on 7358760.

    @Test func anEarlyAnswerLeavesAnotherScreensReadAlone() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anEarlyAnswerLeavesAnotherScreensReadAlone") }

        var s = strip()
        let id = s.coverFlowAlbums[2].id
        send(&s, .flowTap(index: 2), now: 200)
        #expect(beats(&s, from: 201, to: 201) == [id])
        let token = s.inner.early?.token ?? -1
        let n = s.stack.count
        s.stack[n - 1].loading = true  // another read runs for the screen on top, with its own token
        s.stack[n - 1].token = token + 100
        send(&s, .tracksLoaded(token: token, playlist: id, tracks: nil), now: 201.5)
        #expect(s.inner.early == nil)
        #expect(s.stack[n - 1].loading && !s.stack[n - 1].error)  // that read is not ended by the early answer
    }

    @Test func tryAgainAfterTheLimitCutAnAdoptedEarlyReadReadsAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) tryAgainAfterTheLimitCutAnAdoptedEarlyReadReadsAgain") }

        var s = InnerSongReadTests().mixInTheMiddle()
        let mix = InnerSongReadTests.mix
        #expect(reads(send(&s, .tick, now: 103)) == [mix])  // the early read
        let early = s.inner.early?.token ?? -1
        let open = send(&s, InnerSongReadTests().tap(s), now: 103.2)
        #expect(reads(open).isEmpty && s.inner.songs?.token == early)  // the open takes it
        s.offlineBox.value.path = false  // the network goes
        s.offlineBox.value.noNetwork = true
        send(&s, .tick, now: 103.2 + AppState.loadLimit)
        #expect(s.innerPage == .cantReach)
        s.offlineBox.value.path = true  // it comes back
        s.offlineBox.value.noNetwork = false
        let fx = send(&s, .select, now: 120)  // the page's Try Again
        let again = s.inner.songs?.token ?? -1
        #expect(again != early && fx.contains(.fetchTracks(token: again, playlist: mix)))
    }
    // Codex on 7952133.

    @Test func aFailedOpenReadDoesNotStopTheEarlyReadOfAnotherAlbum() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedOpenReadDoesNotStopTheEarlyReadOfAnotherAlbum") }

        var s = strip()
        let two = s.coverFlowAlbums[2].id, three = s.coverFlowAlbums[3].id
        send(&s, .flowTap(index: 2), now: 200)
        send(&s, .flowTap(index: 2), now: 201)  // opens before any tick: its own read
        let token = s.inner.songs?.token ?? -1
        #expect(s.inner.open && s.inner.songs?.list == two && s.inner.early == nil)
        send(&s, .tracksLoaded(token: token, playlist: two, tracks: nil), now: 201.5)
        #expect(s.inner.songs?.failed == true)
        send(&s, .albumClose, now: 202)
        send(&s, .flowTap(index: 3), now: 203)
        #expect(beats(&s, from: 203, to: 206) == [three])
    }

    @Test func songsAnotherScreenReadShowWhileTheOpensReadStillRuns() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) songsAnotherScreenReadShowWhileTheOpensReadStillRuns") }

        var s = strip()
        let id = s.coverFlowAlbums[2].id
        send(&s, .flowTap(index: 2), now: 200)
        send(&s, .flowTap(index: 2), now: 201)  // opens: its own read runs
        #expect(s.innerPage == .loading)
        s.loadedTracks.insert(id)  // the outer Cover Flow read the whole album meanwhile
        #expect(s.innerPage == .songs)
    }
}
