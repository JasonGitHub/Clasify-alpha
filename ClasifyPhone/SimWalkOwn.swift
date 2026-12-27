#if SIM_WALK || (DEBUG && targetEnvironment(simulator))
import ClasifyCore
import CoreGraphics
import UIKit

/// #1453: the walk's own files: songs with no cover from Apple, whose drawn pictures come from a made-up
/// phone library, through the real `CatalogCoverReader`, `OwnCovers` and `OwnCoverLookUp`. Albums 1 to 3
/// have a picture (3's is wide), album 4 has none. Only drawn shapes.
@MainActor enum SimWalkOwn {
    static let perAlbum = 3
    /// The sizes the app read, for the steps.
    private(set) static var given: Set<Int> = []

    static let picture: @MainActor (UInt64, Int) async -> CGImage? = { persistentID, side in
        guard let whole = drawn(persistentID), let image = PhoneOwnPictures.square(whole, side: side) else { return nil }
        given.insert(side)
        return image
    }

    private static func album(_ persistentID: UInt64) -> Int { Int(persistentID - 1) / perAlbum + 1 }

    private static func drawn(_ persistentID: UInt64) -> UIImage? {
        let a = album(persistentID)
        guard a < 4 else { return nil }
        let size = CGSize(width: a == 3 ? 900 : 600, height: 600), hue = CGFloat(a) * 0.27
        return UIGraphicsImageRenderer(size: size).image { context in
            UIColor(hue: hue, saturation: 0.55, brightness: 0.85, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor(hue: hue + 0.1, saturation: 0.3, brightness: 0.98, alpha: 1).setFill()
            for ring in 0..<a { context.cgContext.fillEllipse(in: CGRect(x: size.width / 2 - 200, y: CGFloat(60 + ring * 90), width: 400, height: 300)) }
        }
    }

    /// The made-up phone library: item n is the song with ID n.
    private struct Items: OwnCoverItems {
        let songs: [OwnCoverSong]
        func item(_ persistentID: UInt64) -> OwnCoverItem? {
            songs.first { $0.id == "\(persistentID)" }.map { OwnCoverItem(persistentID: persistentID, key: $0.key, album: (persistentID - 1) / 3 + 1) }
        }
        func items(titled title: String) -> [OwnCoverItem] { songs.filter { $0.title == title }.compactMap { UInt64($0.id).flatMap(item) } }
        func all() -> [OwnCoverItem] { songs.compactMap { UInt64($0.id).flatMap(item) } }
        func hasArtwork(_ persistentID: UInt64) -> Bool { persistentID <= 9 }
        func opens(_ persistentID: UInt64) -> Bool { persistentID <= 9 }
    }

    /// The songs as the phone's library read gives them.
    static func songs() async -> [Track] {
        let plain = (1...4 * perAlbum).map { n in
            let a = (n - 1) / perAlbum + 1
            return Track(id: "\(n)", title: "Own Song \(a)-\((n - 1) % perAlbum + 1)", artist: "Own Artist", duration: 200,
                         album: Album(id: "applemusic:album:swo\(a)", name: "Own Album \(a)", artist: "Own Artist"), number: (n - 1) % perAlbum + 1)
        }
        let items = Items(songs: plain.map { OwnCoverSong(id: $0.id, key: $0.title, title: $0.title) })
        var lookUp = OwnCoverLookUp()
        let own = OwnCovers(songs: plain.map(\.id)) { ids in lookUp.find(items.songs.filter { ids.contains($0.id) }, in: items) { 0 } }
        let read = await CatalogCoverReader().covers(for: [], saved: { _ in nil }, now: 0, own: own) { _ in CatalogAnswer(songs: [], complete: true) }
        return plain.map { song in
            Track(id: "applemusic:song:" + song.id, title: song.title, artist: song.artist, duration: song.duration, coverID: read.covers[song.id]?.small,
                  album: song.album, disc: 1, number: song.number, largeCoverID: read.covers[song.id]?.large)
        }
    }
}

/// Steps "own …": the half screen, a song's Now Playing and Cover Flow show the drawn pictures, and an
/// album with none keeps the notes mark in Cover Flow. The stills are "own-…".
extension SimWalkRun {
    func own() async {
        // phone.yml ends the app 300 s after its start.
        guard elapsed < 240 else { return PlayLog.shared.add("simwalk own: NOT RUN, the walk took \(Int(elapsed)) s") }
        let songs = await SimWalkOwn.songs()
        step("own covers found", songs.filter { $0.coverID.map(LibraryCover.isOne) == true }.count == 9)
        send(.accountChanged)
        SimWalkLibrary.own = songs
        step("own library", await until(20) { self.s.signedIn && self.s.top.screen == .main && self.s.albums.count == 4 && self.s.playlistsLoaded })

        step("own albums", await open({ $0 == .albums }, { $0 == .albums }))
        step("own half screen", await until(5) { self.s.mainArt.first?.coverID.map(LibraryCover.isOne) == true && SimWalkOwn.given.contains(640) })
        await wait(0.8)
        await shot("own-half")
        send(.select)
        step("own album", await until(3) { if case .albums = self.s.top.screen { false } else { !self.s.top.loading } })
        step("own song", await open({ if case .track = $0 { true } else { false } }, { $0 == .now }))
        await wait(1.5)
        await shot("own-now")
        step("own back", await backToMain())

        step("own cover flow", await open({ $0 == .coverFlow }, { $0 == .coverFlow }))
        for _ in 0..<2 { send(.wheel(1)); await wait(0.3) }  // album 3 in the middle, album 4 next to it
        await wait(1.5)
        step("own no picture", s.albumCovers.count == 3 && s.coverFlowAlbums.count == 4)
        await shot("own-flow")
        step("own cover flow back", await backToMain())
    }
}
#endif
