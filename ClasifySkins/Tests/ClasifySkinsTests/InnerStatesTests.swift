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



    /// #1265 MATCH pictures: the open Duo at first run, the same after Apple's question is refused,
    /// and Access Is Off after setup. The note cover and its words; a button only on Access Is Off.




}
