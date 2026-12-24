import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Part 9 of the inner album screen (#1170): its own looks before and without albums. Each look
/// gets a unit test and a 3x picture for the MATCH (`SNAPSHOT_DIR`, `duo-inner-state-<what>.png`):
/// loading, no albums, no downloaded albums, can't reach, offline with an album closed and open,
/// on the Duo (951 x 669) and on an iPhone 17 Pro Max on its side (956 x 440).
@Suite @MainActor struct InnerStatesTests {
    let shots = InnerAlbumScreenSnapshotTests()
    static let duo = InnerAlbumScreenSnapshotTests.duo, side = InnerAlbumScreenSnapshotTests.side
    static func at(_ t: Double) -> Dependencies { InnerSleeveSnapshotTests.at(t) }

    // MARK: States, made by the reducer as the app makes them

    static func wide(_ state: AppState) -> AppState {
        var s = state
        _ = reduce(&s, .screenShape(.wide), at(100))
        return s
    }

    /// Unfolded with the albums never read: the screen's own read runs.
    static func loading() -> AppState {
        var s = InnerAlbumScreenSnapshotTests.albums()
        s.loadedTracks = []
        return wide(s)
    }

    /// The screen's read answered with nothing.
    static func cantReach() -> AppState {
        var s = loading()
        _ = reduce(&s, .tracksLoaded(token: s.inner.load?.token ?? -1, playlist: Playlist.libraryID, tracks: nil), at(102))
        return s
    }

    static func noAlbums() -> AppState { wide(InnerAlbumScreenSnapshotTests.albums(0)) }

    /// Offline, and the downloaded read found nothing.
    static func noDownloads() -> AppState {
        var s = InnerAlbumScreenSnapshotTests.albums()
        s.offlineSetting = true
        _ = reduce(&s, .downloadedRead(DownloadedSet(songs: [])), at(99))
        return wide(s)
    }

    /// Offline with albums (the downloaded set not read yet: the lists are as they were).
    static func offline() -> AppState {
        var s = InnerAlbumScreenSnapshotTests.albums()
        s.offlineSetting = true
        return wide(s)
    }

    /// #1265: the open Duo during setup (`screen`: the step on the outer display), and after setup
    /// with Apple Music access turned off (`.accessDenied` signs out and starts the stack there).
    static func welcome(_ screen: Screen = .hello) -> AppState {
        var s = InnerAlbumScreenSnapshotTests.albums()
        s.setupDone = false; s.signedIn = false; s.stack = [Frame(screen: screen)]
        return wide(s)
    }

    /// #1287: set up, but this iPhone was never asked for access: the login at the bottom.
    static func neverAsked() -> AppState {
        var s = InnerAlbumScreenSnapshotTests.albums()
        s.signedIn = false; s.stack = [Frame(screen: .login)]
        return wide(s)
    }

    static func accessOff() -> AppState {
        var s = InnerAlbumScreenSnapshotTests.albums()
        s.signedIn = false; s.stack = [Frame(screen: .accessOff)]
        return wide(s)
    }

    // MARK: Unit tests of the looks

    @Test func eachStateIsTheLookTheReducerGives() {
        #expect(Self.loading().innerLook == .loading)
        #expect(Self.cantReach().innerLook == .cantReach)
        #expect(Self.noAlbums().innerLook == .noAlbums)
        #expect(Self.noDownloads().innerLook == .noDownloads)
        #expect(Self.offline().innerLook == .albums && Self.offline().isOffline)
    }

    @Test func theWordsAndButtonsAreTheSpecs() {
        #expect(InnerStates.message(.noAlbums) == InnerMessage(
            mark: .notes, title: "No Albums Yet", line: "Albums you add in Apple Music show up here.",
            button: "Open Apple Music", action: .openMusicApp))
        #expect(InnerStates.message(.noDownloads) == InnerMessage(
            mark: .notes, title: "No Downloaded Albums", line: "Albums you download in Apple Music show up here.",
            button: "Open Apple Music", action: .openMusicApp))
        // Try Again is the front's retry, `.select`, which the reducer routes to the inner read.
        #expect(InnerStates.message(.cantReach) == InnerMessage(
            mark: .cloud, title: "Can’t Reach Apple Music", line: "Check your connection.",
            button: "Try Again", action: .select))
        for look in [InnerLook.today, .loading, .albums] { #expect(InnerStates.message(look) == nil) }
        // #1265: the welcome has no button; Access Is Off opens Settings.
        #expect(InnerStates.message(.welcome) == InnerMessage(
            mark: .notes, title: "Welcome to myPod", line: "Close your iPhone to set up.", button: nil, action: nil))
        #expect(InnerStates.message(.accessOff) == InnerMessage(
            mark: .notes, title: "Access Is Off", line: "Turn it on in Settings.", button: "Open Settings", action: .openSettings))
        #expect(InnerStates.neutral(.welcome) && InnerStates.neutral(.accessOff))
    }

    @Test func theFirstRunAndAccessOffLooksAreTheReducers() {
        #expect(Self.welcome().innerLook == .welcome && Self.welcome(.accessOff).innerLook == .welcome)
        #expect(Self.accessOff().innerLook == .accessOff)
        #expect(Self.neverAsked().innerLook == .welcome && Self.neverAsked().innerBar == nil)  // #1287
        #expect(Self.welcome().innerBar == nil && Self.accessOff().innerBar == nil, "no bar")
        var off = Self.accessOff()
        #expect(reduce(&off, InnerStates.message(.accessOff)!.action!, Self.at(103)) == [.openPrivacy])
    }

    @Test func theButtonsDoWhatTheyNameInTheReducer() {
        var none = Self.noAlbums()
        #expect(reduce(&none, InnerStates.message(.noAlbums)!.action!, Self.at(103)) == [.openMusicApp])
        var cant = Self.cantReach()
        let fx = reduce(&cant, InnerStates.message(.cantReach)!.action!, Self.at(103))
        #expect(cant.innerLook == .loading)
        #expect(fx.contains(.fetchTracks(token: cant.inner.load?.token ?? -1, playlist: Playlist.libraryID)))
    }

    @Test func onlyTheStatesDrawTheNeutralLook() {
        #expect(InnerStates.neutral(.loading) && InnerStates.neutral(.noAlbums) && InnerStates.neutral(.noDownloads)
                && InnerStates.neutral(.cantReach))
        #expect(!InnerStates.neutral(.albums) && !InnerStates.neutral(.today))
    }

    @Test func theAirplaneShowsOnEveryLookWhileOfflineAndOnlyThere() {
        #expect(InnerStates.airplane(Self.noDownloads()) && InnerStates.airplane(Self.offline()))
        var loading = Self.loading()
        loading.offlineSetting = true
        #expect(InnerStates.airplane(loading))
        #expect(!InnerStates.airplane(Self.noAlbums()) && !InnerStates.airplane(Self.cantReach()))
        // Not on today's screen (an upright phone, offline): the airplane is the title bar's there.
        var upright = InnerAlbumScreenSnapshotTests.albums()
        upright.offlineSetting = true
        #expect(upright.isOffline && !InnerStates.airplane(upright))
    }

    @Test func theLightPassesEveryOneAndAHalfSecondsLeftToRight() {
        for t in stride(from: 0.0, to: 6, by: 0.05) {
            let f = InnerStates.light(at: t, cover: 0)
            #expect(f >= 0 && f < 1)
            let later = abs(InnerStates.light(at: t + 1.5, cover: 0) - f)
            #expect(later < 1e-9 || abs(later - 1) < 1e-9, "one pass is 1.5 s")
        }
        // The middle cover: the band's center on the cover's center at 0.75 s (the mock's delay -3 s).
        #expect(abs(InnerStates.light(at: 0.75, cover: 0) - 0.5) < 1e-9)
        // Each cover to the right is 0.07 s behind.
        #expect(abs(InnerStates.light(at: 0.82, cover: 1) - 0.5) < 1e-9)
        #expect(abs(InnerStates.light(at: 0.68, cover: -1) - 0.5) < 1e-9)
    }

    @Test func theEmptyStripIsTheStripAtRestAroundItsMiddle() {
        let duo = InnerStates.strip(InnerLayout(width: 951, height: 669))
        #expect(duo.middle == 6 && duo.covers.count == 13 && duo.covers.last?.index == 6)
        // On its side all 17 places at rest reach into the screen (each inner edge is inside the
        // side fade), as the albums' strip draws them.
        let side = InnerStates.strip(InnerLayout(width: 956, height: 440))
        #expect(side.middle == 8 && side.covers.count == 17 && side.covers.contains { $0.index == 16 })
    }

    @Test func theSizesAreTheMocks() {
        #expect(InnerStateSizes.of(.duo) == .duo && InnerStateSizes.of(.side) == .side)
        #expect(InnerStateSizes.duo.buttonTop == 580 && InnerStateSizes.duo.buttonHeight == 48)
        #expect(InnerStateSizes.side.buttonTop == 360 && InnerStateSizes.side.buttonHeight == 44)
        #expect(InnerStateSizes.duo.titleShape == CGSize(width: 162, height: 19) && InnerStateSizes.duo.lineShape == CGSize(width: 98, height: 12))
        #expect(InnerStateSizes.side.titleShape == CGSize(width: 138, height: 16) && InnerStateSizes.side.lineShape == CGSize(width: 84, height: 11))
        #expect(InnerStateSizes.duo.airplaneTop == 29 && InnerStateSizes.duo.airplaneRight == 38)
        #expect(InnerStateSizes.side.airplaneTop == 26 && InnerStateSizes.side.airplaneRight == 40)
    }

    // MARK: Pictures

    /// The screen, read back; also saved as `duo-inner-state-<what>.png`.
    func render(_ s: AppState, size: CGSize = duo, place: Double = 4, fold: Double = 0, light: Double = 0,
                _ what: String) throws -> NSBitmapImageRep {
        let view = InnerAlbumFrame(state: s, place: place, size: size, fold: fold, scrolls: false, lightTime: light)
            .environment(\.artwork, InnerAlbumScreenSnapshotTests.art)
        let renderer = ImageRenderer(content: view)
        renderer.scale = CGFloat(InnerAlbumScreenSnapshotTests.scale)
        let image = try #require(renderer.cgImage, "\(what): no picture")
        let bitmap = NSBitmapImageRep(cgImage: image)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("duo-inner-state-\(what).png"))
        }
        return bitmap
    }

    func gray(_ c: (r: Int, g: Int, b: Int)) -> Int { (c.r + c.g + c.b) / 3 }

    @Test func loadingShowsEmptyCoversALightAndTwoShapes() throws {
        let m = InnerMeasures.duo, s = Self.loading()
        // 0.75 s: the light on the middle cover's center; 0 s: the light is off every cover's middle.
        let lit = try render(s, light: 0.75, "loading")
        let dark = try render(s, light: 0, "loading-light-off")
        let center = (m.center, m.top + m.side / 2 + 60)  // under the note
        let a = shots.rgb(lit, center.0, center.1), b = shots.rgb(dark, center.0, center.1)
        #expect(gray(a) > gray(b) + 12, "the light: \(a) over \(b)")
        // The empty cover, not an album's: grey blue (#434d58 near the middle of its light).
        #expect(b.b > b.r && gray(b) > 45 && gray(b) < 110, "empty cover \(b)")
        // The title shape (white 22 %) on the title's line, the artist shape under it.
        let titleTop = m.top + m.side + m.titleGap
        let shape = shots.rgb(lit, m.center, titleTop + 7 + 9.5), beside = shots.rgb(lit, m.center + 120, titleTop + 7 + 9.5)
        #expect(gray(shape) > gray(beside) + 25, "title shape \(shape) over \(beside)")
        let line = shots.rgb(lit, m.center, titleTop + 7 + 19 + 19 + 6)
        #expect(gray(line) > gray(beside) + 12, "artist shape \(line)")
        // No album title: no white text on the title's line.
        #expect(shots.brightest(lit, top: titleTop, height: m.titleLine) < 120)
        _ = try render(s, size: Self.side, light: 0.75, "side-loading")
    }

    @Test func noAlbumsShowsItsWordsAndTheButtonAtTheBarsPlace() throws {
        let m = InnerMeasures.duo
        let shot = try render(Self.noAlbums(), "no-albums")
        // The middle empty cover with its note (white 62 %) at the center.
        let note = shots.brightest(shot, top: m.top + m.side * 0.35, height: m.side * 0.3)
        #expect(note > 140, "the note \(note)")
        #expect(shots.brightest(shot, top: m.top + m.side + m.titleGap, height: m.titleLine) > 200, "no title")
        // The glass button (white 13 %) is lighter than the background beside it.
        let button = shots.rgb(shot, m.center - 80, 580 + 6), beside = shots.rgb(shot, m.center - 200, 580 + 6)
        #expect(gray(button) > gray(beside) + 15, "button \(button) over \(beside)")
        // The middle cover's deep shadow: its own (`0 26px 60px rgba(0,0,0,.46)`) over the middle
        // empty place's (`0 22px 50px rgba(0,0,0,.42)` at 85 %), as in the mock. CLA-402: the mock's
        // saved bytes read 24 just below the cover and 38 beside it; with the middle place left
        // out of the strip this read 31 and 46.
        let below = gray(shots.raw(shot, m.center, m.top + m.side + 6))
        let besideCover = gray(shots.raw(shot, m.center + m.side / 2 + 6, m.top + m.side / 2))
        #expect(below >= 19 && below <= 29, "below the cover \(below), mock 24")
        #expect(besideCover >= 33 && besideCover <= 43, "beside the cover \(besideCover), mock 38")
        _ = try render(Self.noAlbums(), size: Self.side, "side-no-albums")
    }

    /// #1265 MATCH pictures: the open Duo at first run, the same after Apple's question is refused,
    /// and Access Is Off after setup. The note cover and its words; a button only on Access Is Off.
    @Test func theWelcomeAndAccessOffShowTheirWords() throws {
        let m = InnerMeasures.duo
        let cases: [(AppState, String, Bool)] = [(Self.welcome(), "welcome", false),
                                                 (Self.welcome(.accessOff), "welcome-access-refused", false),
                                                 (Self.neverAsked(), "welcome-never-asked", false),
                                                 (Self.accessOff(), "access-off", true)]
        for (state, what, button) in cases {
            let shot = try render(state, what)
            #expect(self.shots.brightest(shot, top: m.top + m.side * 0.35, height: m.side * 0.3) > 140, "\(what): the note")
            #expect(self.shots.brightest(shot, top: m.top + m.side + m.titleGap, height: m.titleLine) > 200, "\(what): no title")
            // "Open Settings" is shorter than "Open Apple Music": read 50 points left of the middle.
            let glass = self.shots.rgb(shot, m.center - 50, 580 + 6), beside = self.shots.rgb(shot, m.center - 200, 580 + 6)
            let lighter = gray(glass) - gray(beside)
            #expect(button ? lighter > 15 : abs(lighter) < 6, "\(what): button \(glass) beside \(beside)")
        }
    }

    @Test func noDownloadsShowsItsOwnWordsAndTheAirplane() throws {
        let m = InnerMeasures.duo, sizes = InnerStateSizes.duo
        let shot = try render(Self.noDownloads(), "no-downloads")
        #expect(shots.brightest(shot, top: m.top + m.side + m.titleGap, height: m.titleLine) > 200, "no title")
        // The airplane's middle, white 80 %, top right.
        let air = shots.rgb(shot, m.width - sizes.airplaneRight - 11, sizes.airplaneTop + 10)
        #expect(gray(air) > 170, "airplane \(air)")
        _ = try render(Self.noDownloads(), size: Self.side, "side-no-downloads")
    }

    @Test func cantReachShowsTheCloudAndTryAgain() throws {
        let m = InnerMeasures.duo
        let shot = try render(Self.cantReach(), "cant-reach")
        let cloud = shots.brightest(shot, top: m.top + m.side * 0.4, height: m.side * 0.2)
        #expect(cloud > 140, "the cloud \(cloud)")
        let button = shots.rgb(shot, m.center - 40, 580 + 6), beside = shots.rgb(shot, m.center - 200, 580 + 6)
        #expect(gray(button) > gray(beside) + 15, "button \(button) over \(beside)")
        // No airplane online.
        let air = shots.rgb(shot, m.width - 38 - 11, 29 + 10)
        #expect(gray(air) < 90, "airplane online \(air)")
        _ = try render(Self.cantReach(), size: Self.side, "side-cant-reach")
    }

    @Test func offlineTheAlbumsShowWithTheAirplaneAlsoWhenOpen() throws {
        let m = InnerMeasures.duo, sizes = InnerStateSizes.duo
        let closed = try render(Self.offline(), "offline")
        #expect(shots.near(shots.rgb(closed, m.center, m.top + m.side / 2), try shots.flat("c4")), "the album in the middle")
        #expect(gray(shots.rgb(closed, m.width - sizes.airplaneRight - 11, sizes.airplaneTop + 10)) > 170, "airplane")
        var open = InnerSleeveSnapshotTests.opened()
        open.offlineSetting = true
        let shot = try render(open, fold: 1, "offline-open")
        #expect(gray(shots.rgb(shot, m.width - sizes.airplaneRight - 11, sizes.airplaneTop + 10)) > 170, "airplane, open")
        _ = try render(Self.offline(), size: Self.side, "side-offline")
        let s = InnerStateSizes.side, side = InnerMeasures.side
        let sideShot = try render(open, size: Self.side, fold: 1, "side-offline-open")
        #expect(gray(shots.rgb(sideShot, side.width - s.airplaneRight - 11, s.airplaneTop + 10)) > 170, "airplane on its side")
    }

    @Test func theAlbumsLookIsTheSameAsBefore() throws {
        // Online, wide, with albums: the albums' look as drawn before part 9 (the frame drew no state).
        let before = try render(InnerAlbumScreenSnapshotTests.albums(), "albums-before")
        let now = try render(Self.wide(InnerAlbumScreenSnapshotTests.albums()), "albums-wide")
        // CLA-402: wide, the bar shows the middle album's first song (nothing played yet, spec 7);
        // the frame before the bar drew none. The bar's own tests are InnerBarSnapshotTests.
        let m = InnerMeasures.duo
        for x in stride(from: 20.0, to: 951, by: 70) {
            for y in stride(from: 20.0, to: 669, by: 60)
            where !(x >= m.barLeft && x <= m.barLeft + m.barWidth && y >= m.barTop && y <= m.barTop + m.barHeight) {
                let a = shots.rgb(before, x, y), b = shots.rgb(now, x, y)
                #expect(a.r == b.r && a.g == b.g && a.b == b.b, "(\(x), \(y)): \(a) vs \(b)")
            }
        }
    }
}
