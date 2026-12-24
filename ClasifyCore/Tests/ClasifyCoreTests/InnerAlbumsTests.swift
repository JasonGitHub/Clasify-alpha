import Testing
@testable import ClasifyCore

/// #1170: the Duo inner display's album screen in Core: the `.wide` shape, what the inner shows,
/// the finger on its strip, and folds (plan F1, F4, F5, F7).
@Suite struct InnerAlbumsTests {
    /// Apple Music on the phone, set up, on the main menu, with ten albums read (one song each).
    static func apple(_ names: [String] = tenAlbums) -> AppState {
        var s = AppState(platform: .phone)
        s.setupDone = true; s.signedIn = true
        s.service = .appleMusic; s.words = .appleMusic
        s.stack = [Frame(screen: .main)]
        let tracks = names.enumerated().map { i, name in
            Track(id: "t\(i)", title: "t\(i)", artist: "a", duration: 100, album: Album(id: "applemusic:album:\(i)", name: name))
        }
        s.library = [Playlist(id: Playlist.libraryID, name: "Library", tracks: tracks)]
        s.loadedTracks = [Playlist.libraryID]
        return s
    }

    /// The same, unfolded and held wide.
    static func wide(_ names: [String] = tenAlbums) -> AppState {
        var s = apple(names)
        send(&s, .screenShape(.wide))
        return s
    }

    func id(_ s: AppState, _ i: Int) -> String { s.coverFlowAlbums[i].id }

    @Test func onlyTheInnerDisplayHeldWideIsWide() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyTheInnerDisplayHeldWideIsWide") }

        // #1184: every iPhone on its side is wide too.
        let wide: [(Double, Double)] = [(951, 669), (800, 669), (900, 600), (956, 440), (932, 430), (667, 375), (568, 320)]
        for (width, height) in wide {
            #expect(PhoneScreen.shape(width: width, height: height) == .wide, "\(width) x \(height)")
        }
        // Upright, a part of it, the outer display (also on its side).
        let notWide: [(Double, Double)] = [(669, 951), (799, 669), (700, 669), (951, 599), (800, 800),
                                           (466, 678), (678, 466)]
        for (width, height) in notWide {
            #expect(PhoneScreen.shape(width: width, height: height) != .wide, "\(width) x \(height)")
        }
        for (width, height) in PhoneScreenTests.tall {
            #expect(PhoneScreen.shape(width: width, height: height) == .tall, "\(width) x \(height)")
        }
    }

    /// The inner look of a wide state after `change`. Each state lives in this call's own frame,
    /// so a test that checks many states holds none of them while the next unfold runs (#1179:
    /// several `AppState` locals in one test frame, on top of the unfold, can pass the 512 KB stack).
    @inline(never) static func look(_ change: (inout AppState) -> Void = { _ in }) -> InnerLook {
        var s = wide()
        change(&s)
        return s.innerLook
    }

    @Test func theInnerShowsTodaysScreenUnlessAppleMusicIsSetUpOnTheWidePhone() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theInnerShowsTodaysScreenUnlessAppleMusicIsSetUpOnTheWidePhone") }

        #expect(Self.look() == .albums)
        #expect(Self.apple().innerLook == .today)  // not wide
        #expect(Self.look { $0.platform = .mac } == .today)
        #expect(Self.look { $0.service = .spotify } == .today)
        #expect(Self.look { $0.setupDone = false } == .welcome)  // #1265: never the front screen in setup
        #expect(Self.look { $0.signedIn = false } == .today)
        for screen in AppState.innerHides {
            #expect(Self.look { $0.stack.append(Frame(screen: screen)) } == .today, "\(screen)")
        }
        // The outer's screens stay under it.
        #expect(Self.look { $0.stack.append(Frame(screen: .settings)) } == .albums)
    }

    @Test func theInnerShowsLoadingCantReachAndNoAlbums() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theInnerShowsLoadingCantReachAndNoAlbums") }

        var s = Self.wide()
        s.loadedTracks = []
        #expect(s.innerLook == .loading)
        s.inner.load = InnerLoad(token: 3)
        #expect(s.innerLook == .loading)
        s.inner.load?.failed = true
        #expect(s.innerLook == .cantReach)
        let empty = Self.wide([])
        #expect(empty.innerLook == .noAlbums)
        #expect(empty.innerShows && !Self.apple().innerShows)
    }

    @Test func theStripsNumbersAreTheMocksAndCoverFlowsStayAsTheyWere() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStripsNumbersAreTheMocksAndCoverFlowsStayAsTheyWere") }

        #expect(InnerStripPhysics.give == 0.35 && InnerStripPhysics.lead == 0.3)
        #expect(abs(2 * Double.pi / InnerStripPhysics.glideResponse - 12) < 1e-9)
        #expect(abs(2 * Double.pi / InnerStripPhysics.openResponse - 10.5) < 1e-9)
        #expect(InnerStripPhysics.pointsPerCover == 165 && InnerStripPhysics.pointsPerFold == 400)
        #expect(InnerStripPhysics.closeBelow == 0.62 && InnerStripPhysics.closeLead == 0.18)
        // The front's Cover Flow keeps its own motion.
        #expect(CoverFlowSwipe.snapSpeed == 2.2 && CoverFlowSwipe.snapLead == 0.12)
        #expect(CoverFlowSwipe.decay == 0.04 && CoverFlowSwipe.settle == 0.2)
        #expect(CoverFlowSpring.response == 0.3 && CoverFlowSpring.restGap == 0.0005 && CoverFlowSpring.restSpeed == 0.01)
        // Past an end the strip gives; a lift looks 0.3 s ahead.
        #expect(InnerStripPhysics.pos(start: 0, travel: 2, count: 10) == -0.7)
        #expect(abs(InnerStripPhysics.pos(start: 9, travel: -2, count: 10) - 9.7) < 1e-9)
        #expect(InnerStripPhysics.pos(start: 4, travel: 1.5, count: 10) == 2.5)
        #expect(InnerStripPhysics.target(place: 2.4, velocity: 1, count: 10) == 3)
        #expect(InnerStripPhysics.target(place: 2.4, velocity: -1, count: 10) == 2)
        #expect(InnerStripPhysics.target(place: 8.8, velocity: 20, count: 10) == 9)
        #expect(InnerStripPhysics.target(place: -0.7, velocity: -5, count: 10) == 0)
    }

    @Test func aDragMovesTheStripAndALiftGlidesToOneAlbum() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aDragMovesTheStripAndALiftGlidesToOneAlbum") }

        var s = Self.wide()
        let front = s.stack
        #expect(s.innerIndex == 0)
        send(&s, .flowDrag(travel: -2.4), now: 100)  // toward the last album
        #expect(s.inner.drag == InnerDrag(start: 0, travel: -2.4) && s.inner.middle == id(s, 2))
        #expect(s.innerPlace(at: 100) == 2.4)
        send(&s, .flowLift(velocity: 3), now: 100)  // 2.4 + 0.9 = 3.3: album 3
        #expect(s.inner.drag == nil && s.inner.glide?.target == 3 && s.inner.middle == id(s, 3))
        #expect(abs(s.innerPlace(at: 100) - 2.4) < 1e-9)
        #expect(abs(s.innerPlace(at: 103) - 3) < 1e-3)
        #expect(s.stack == front)  // the outer's screens do not change
        // A late Cover Flow coast step changes nothing on the inner.
        let before = s.inner
        send(&s, .flowStep(token: 1, last: false), now: 101)
        #expect(s.inner == before && s.stack == front)
    }

    @Test func aLibraryChangeMovesTheStripWithItsMiddleAlbum() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLibraryChangeMovesTheStripWithItsMiddleAlbum") }

        var s = Self.wide()
        send(&s, .flowTap(index: 5), now: 100)
        let middle = s.inner.middle
        #expect(s.inner.glide != nil && abs(s.innerPlace(at: 110) - 5) < 1e-6)
        // An album that sorts first comes in: the middle album is now 6th.
        let extra = Track(id: "t99", title: "t99", artist: "a", duration: 100, album: Album(id: "applemusic:album:99", name: "Aaa"))
        s.library[0].tracks.append(extra)
        #expect(s.inner.middle == middle && s.innerIndex == 6)
        #expect(abs(s.innerPlace(at: 110) - 6) < 1e-6)
    }

    @Test func theStripGivesPastTheEnds() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStripGivesPastTheEnds") }

        var s = Self.wide()
        send(&s, .flowDrag(travel: 2), now: 100)  // past the first album
        #expect(s.innerPlace(at: 100) == -0.7 && s.inner.middle == id(s, 0))
        send(&s, .flowLift(velocity: 0), now: 100)
        #expect(s.inner.glide?.target == 0)
    }

    @Test func aTapBringsASideAlbumToTheMiddleAndOpensTheMiddleOne() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aTapBringsASideAlbumToTheMiddleAndOpensTheMiddleOne") }

        var s = Self.wide()
        send(&s, .flowTap(index: 4), now: 100)
        #expect(s.inner.glide?.target == 4 && s.inner.middle == id(s, 4) && !s.inner.open)
        #expect(s.top.screen == .main)  // not the front's center press
        send(&s, .flowTap(index: 4), now: 110)  // at rest on album 4
        #expect(s.inner.open && s.inner.glide == nil)
        // An open album takes no drag and no tap on the strip.
        send(&s, .flowDrag(travel: 1), now: 111)
        send(&s, .flowTap(index: 2), now: 111)
        #expect(s.inner.drag == nil && s.inner.middle == id(s, 4) && s.inner.open)
    }

    @Test func otherLooksTakeNoFinger() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) otherLooksTakeNoFinger") }

        var s = Self.wide()
        s.loadedTracks = []
        send(&s, .flowDrag(travel: -2), .flowTap(index: 0))
        // The finger changed nothing; the loading look's own read (#1181) is all that started.
        var untouched = InnerAlbums()
        untouched.load = s.inner.load
        untouched.movedAt = 100  // #1259 way B: the unfold's time, not the finger's
        #expect(s.inner.load != nil && s.inner == untouched && s.stack == [Frame(screen: .main)])
    }

    @Test func offTheInnerDisplayTheFingerMovesTheFrontsCoverFlowAsBefore() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) offTheInnerDisplayTheFingerMovesTheFrontsCoverFlowAsBefore") }

        // Spotify on the wide phone: today's screen, so the front's Cover Flow takes the finger.
        var s = withCoverFlow(tenAlbums)
        s.platform = .phone
        send(&s, .select, now: 150)
        send(&s, .screenShape(.wide), now: 150)
        #expect(s.top.screen == .coverFlow && s.top.sel == 5 && !s.innerShows)
        send(&s, .flowDrag(travel: 0), .flowDrag(travel: 2.3), now: 160)
        #expect(s.flowShownPos(at: 160) == 2.7 && s.top.sel == 3)
        #expect(s.inner.drag == nil && s.inner.glide == nil)
    }

    @Test func anUnfoldPutsThePlayingAlbumElseTheFrontsCoverFlowAlbumInTheMiddle() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anUnfoldPutsThePlayingAlbumElseTheFrontsCoverFlowAlbumInTheMiddle") }

        var s = Self.apple()
        s.coverFlowAlbum = id(s, 6)
        send(&s, .screenShape(.wide))
        #expect(s.inner.middle == id(s, 6) && s.innerIndex == 6)
        send(&s, .screenShape(.tall))
        s.current = TrackRef(playlist: Playlist.libraryID, track: "t2")
        send(&s, .screenShape(.wide))
        #expect(s.inner.middle == "applemusic:album:2")
        var first = Self.apple()
        send(&first, .screenShape(.wide))
        #expect(first.inner.middle == nil && first.innerIndex == 0)
    }

    @Test func aFoldStopsTheStripOnTheNearestAlbumWithNothingLeftMoving() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFoldStopsTheStripOnTheNearestAlbumWithNothingLeftMoving") }

        var s = Self.wide()
        send(&s, .flowDrag(travel: -3.4), now: 100)
        send(&s, .screenShape(.short), now: 100)  // F5: folded mid-swipe
        #expect(s.inner.drag == nil && s.inner.glide == nil && s.inner.middle == id(s, 3))
        send(&s, .screenShape(.wide), now: 101)
        #expect(s.inner.middle == nil && s.innerIndex == 0)  // F1 again: nothing played, no front album
        send(&s, .flowTap(index: 7), now: 102)
        // F7: turned upright mid-glide, 0.2 s in: the spring (w 12, from rest) is at
        // 7 - 7 x 3.4 x e^-2.4 = 4.84: the strip stops on album 5, not on the tapped 7.
        let place = s.innerPlace(at: 102.2)
        #expect(abs(place - 4.84) < 0.01)
        send(&s, .screenShape(.tall), now: 102.2)
        #expect(s.inner.glide == nil && s.inner.middle == id(s, 5))
        #expect(!s.innerShows && s.top.screen == .main)
    }

    @Test func anAlbumOpenAtTheFoldIsInTheMiddleClosedAfterTheUnfold() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAlbumOpenAtTheFoldIsInTheMiddleClosedAfterTheUnfold") }

        var s = Self.wide()
        send(&s, .flowTap(index: 5), now: 100)
        send(&s, .flowTap(index: 5), now: 110)
        #expect(s.inner.open)
        s.coverFlowAlbum = id(s, 1)
        send(&s, .screenShape(.short), now: 111)
        #expect(!s.inner.open && s.inner.keepMiddle)
        send(&s, .screenShape(.wide), now: 112)
        #expect(!s.inner.open && !s.inner.keepMiddle && s.inner.middle == id(s, 5))  // F4, not F1
    }

    @Test func theInnerDisplayNeverOpensNowPlayingByItself() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theInnerDisplayNeverOpensNowPlayingByItself") }

        var s = Self.wide()
        s.current = TrackRef(playlist: Playlist.libraryID, track: "t0")
        s.isPlaying = true
        s.lastInputAt = 0
        #expect(!s.idleNowDue(at: 100))
        send(&s, .screenShape(.short))
        #expect(s.idleNowDue(at: 100) == s.features.idleToNowPlaying)
    }
}
