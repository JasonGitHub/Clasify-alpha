import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1425 (`Features.listFirst`): a large library's first load. Its names show at
/// once, a cover on its way is the blue-grey square with the note, and no name moves when the
/// covers come. 1,000 made-up albums of 10 songs, drawn covers. Pictures for Designer 2's MATCH
/// with the mock: `list-first-<phone>-<albums or flow>-<names, part or done>-<white or dark>.png`.
@Suite(.serialized, .longPictures) @MainActor struct ListFirstSnapshotTests {
    typealias Load = (name: String, covers: (Int) -> Bool)
    static let env = Dependencies(now: { 100 }, random: { _ in 0 })
    static let list = Playlist.libraryID

    /// Album `i`'s name. Names sort as their numbers do.
    static func album(_ i: Int) -> String {
        let first = ["Amber", "Autumn", "Blue", "Bright", "Calm", "City", "Copper", "Dawn", "Distant", "Early",
                     "Evening", "Faded", "First", "Golden", "Green", "Harbor", "Hidden", "Island", "Late", "Little",
                     "Lost", "Low", "Marble", "Midnight", "Morning", "Night", "Northern", "Open", "Paper", "Quiet",
                     "River", "Second", "Silver", "Slow", "Small", "Summer", "Velvet", "Warm", "Winter", "Yellow"]
        let second = ["Air", "Avenue", "Bay", "Bridges", "Clouds", "Days", "Echoes", "Fields", "Gardens", "Hills",
                      "Hours", "Lanterns", "Letters", "Lights", "Maps", "Orchard", "Postcards", "Rain", "Roads", "Rooms",
                      "Signals", "Stories", "Streets", "Waves", "Windows"]
        return first[i / 25] + " " + second[i % 25]
    }

    /// The library's songs as their first read gives them: names, no covers.
    static let songs: [ClasifyCore.Track] = (0..<10_000).map { n in
        let i = n / 10
        return ClasifyCore.Track(id: "s\(n)", title: "Song \(n % 10 + 1)", artist: "Artist \(i % 70)", duration: 200,
                                 album: Album(id: "applemusic:album:lf\(i)", name: album(i), artist: "Artist \(i % 70)"),
                                 number: n % 10 + 1, coverUnknown: true)
    }

    /// The names are in, then the covers of the albums that `covers` takes land.
    func state(_ screen: Screen, sel: Int, covers: (Int) -> Bool) throws -> AppState {
        var s = PocketSnapshotTests().phoneLibrary()
        s.setupDone = true
        s.library.removeAll { $0.id == Self.list || $0.id.hasPrefix("spotify:playlist:") }
        s.loadedTracks.remove(Self.list)
        s.stack = [Frame(screen: .main), Frame(screen: screen, loading: true, token: 77)]
        reduce(&s, .coversFound(CoverLanding(list: Self.list, step: .started)), Self.env)
        reduce(&s, .tracksLoaded(token: 77, playlist: Self.list, tracks: Self.songs), Self.env)
        try #require(s.albums.count == 1_000 && !s.top.loading)
        s.top.sel = sel
        s.top.off = max(0, sel - 2)
        if screen == .albums { s.artRow = .album(s.albums[sel].id); s.refreshArt() }
        var landed: [String: CatalogCover] = [:]
        for (n, song) in Self.songs.enumerated() where covers(n / 10) { landed[song.id] = CatalogCover(small: "c\(n / 10)", large: "c\(n / 10)L") }
        if !landed.isEmpty { reduce(&s, .coversFound(CoverLanding(list: Self.list, step: .found, covers: landed)), Self.env) }
        return s
    }

    /// Ten drawn covers, one for each album by its number, far apart in color for neighbors.
    func artwork() throws -> Artwork {
        let made = try (0..<10).map { i -> CGImage in
            let hue = Double(i * 3 % 10) / 10
            let drawn = ZStack {
                Color(hue: hue, saturation: 0.6, brightness: 0.55)
                Circle().fill(Color(hue: hue, saturation: 0.35, brightness: 0.9)).frame(width: 220, height: 220).offset(x: 40, y: 30)
            }.frame(width: 600, height: 600).clipped()
            return try #require(ImageRenderer(content: drawn).cgImage)
        }
        return Artwork { id in Int(id.dropFirst().prefix { $0.isNumber }).map { made[$0 % 10] } }
    }

    /// `selected`: the album in the right half or in the middle.
    func loads(_ selected: Int) -> [Load] {
        [("names", { _ in false }), ("part", { $0 != selected && $0 % 5 < 3 }), ("done", { _ in true })]
    }

    @Test func theNamesShowFirstAndTheCoversComeInPlace() throws {
        let art = try artwork(), shots = ArtistAlbumsSnapshotTests()
        let right = CGRect(x: 160, y: 60, width: 130, height: 60)
        let pane = CGRect(x: 0, y: 20, width: 145, height: PocketMeasures.phone.screenHeight - 21)
        for (what, screen, sel) in [("albums", Screen.albums, 2), ("flow", Screen.coverFlow, 512)] {
            let states = try loads(sel).map { (load: $0.name, state: try state(screen, sel: sel, covers: $0.covers)) }
            for phone in PocketSnapshotTests.phones where phone.name != "16" {
                for (look, scheme) in [("white", ColorScheme.light), ("dark", ColorScheme.dark)] {
                    let pictures = try states.map { try shots.shot($0.state, phone, scheme, art) }
                    for (i, picture) in pictures.enumerated() {
                        let name = "\(phone.name)-\(what)-\(states[i].load)-\(look)"
                        try Self.save(picture, "list-first-\(name)")
                        guard screen == .albums else { continue }
                        // The names stay as they were before the covers came.
                        let list = try PixelDiff.worst(shots.part(picture, phone, pane), shots.part(pictures[0], phone, pane))
                        #expect(list == 0, "\(name): the names")
                        // The right half: the square until the selected album's own cover lands.
                        let half = try PixelDiff.worst(shots.part(picture, phone, right), shots.part(pictures[0], phone, right))
                        #expect((half == 0) == (states[i].load != "done"), "\(name): right half \(half)")
                    }
                }
            }
        }
    }

    /// The iPhone Duo's front display (4:3, two-line rows) shows the same steps:
    /// `duo-outer-list-first-<albums or flow>-<names, part or done>.png`.
    @Test func theDuosFrontDisplayFillsInPlaceToo() throws {
        let art = try artwork(), pictures = PocketSnapshotTests(), duo = PocketSnapshotTests.duoOuter
        let look = PhoneLook.outer43(size: duo.size, safe: duo.safe)
        func part(_ shot: PocketSnapshotTests.Snapshot, _ box: CGRect) throws -> [UInt8] {
            let k = look.scale * 3
            let px = CGRect(x: look.screen.minX * 3 + box.minX * k, y: look.screen.minY * 3 + box.minY * k,
                            width: box.width * k, height: box.height * k).integral
            let cut = try #require(shot.bitmap.cgImage?.cropping(to: px))
            return try #require(K3DRimTests.rgba(cut, cut.width, cut.height))
        }
        for (what, screen, sel) in [("albums", Screen.albums, 2), ("flow", Screen.coverFlow, 512)] {
            var first: PocketSnapshotTests.Snapshot?
            for load in loads(sel) {
                let s = pictures.onDuoOuter(try state(screen, sel: sel, covers: load.covers))
                let shot = try pictures.renderDuoOuter(s, "list-first-\(what)-\(load.name)", artwork: art)
                let names = first ?? shot
                first = names
                guard screen == .albums else { continue }
                let pane = CGRect(x: 0, y: 20, width: 145, height: 204), right = CGRect(x: 160, y: 60, width: 130, height: 60)
                let list = try PixelDiff.worst(part(shot, pane), part(names, pane))
                #expect(list == 0, "\(load.name): the names")
                let half = try PixelDiff.worst(part(shot, right), part(names, right))
                #expect((half == 0) == (load.name != "done"), "\(load.name): right half \(half)")
            }
        }
    }

    /// Part 3: Songs "All" (the library and 500 playlist songs) and a playlist of 200 songs. They draw
    /// titles only, so the whole screen stays as it was when the names came:
    /// `list-first-<phone>-<songs or playlist>-<names, part or done>-<white or dark>.png`.
    @Test func songsAndAPlaylistDoNotChangeWhenTheCoversCome() throws {
        let art = try artwork(), shots = ArtistAlbumsSnapshotTests()
        let outside = (0..<500).map { n in
            ClasifyCore.Track(id: "p\(n)", title: "\(Self.album(n * 2)) Song", artist: "Guest \(n % 40)", duration: 200,
                              album: Album(id: "applemusic:album:out\(n)", name: "Single \(n)", artist: "Guest \(n % 40)"), coverUnknown: true)
        }
        let all = ClasifyCore.Track.titleOrder(Self.songs + outside), playlist = Array(outside.prefix(200))
        func covered(_ songs: [ClasifyCore.Track]) -> [ClasifyCore.Track] {
            songs.enumerated().map { n, song in
                var t = song
                t.coverID = "c\(n % 1_000)"; t.largeCoverID = "c\(n % 1_000)L"; t.coverUnknown = false
                if song.id.hasPrefix("p") { t.album?.id += "-cover" }  // its ID comes from its cover
                return t
            }
        }
        for (what, list, songs) in [("songs", Playlist.allSongsID, all), ("playlist", "applemusic:playlist:lf", playlist)] {
            var names = PocketSnapshotTests().phoneLibrary()
            names.setupDone = true
            names.service = .appleMusic; names.words = .appleMusic
            names.library.removeAll { $0.id == list }
            names.loadedTracks.remove(list)
            if what == "playlist" { names.library.append(Playlist(id: list, name: "Road Trip", tracks: [])) }
            names.stack = [Frame(screen: .main), Frame(screen: .tracks(playlist: list), loading: true, token: 77)]
            reduce(&names, .coversFound(CoverLanding(list: list, step: .started)), Self.env)
            reduce(&names, .tracksLoaded(token: 77, playlist: list, tracks: songs), Self.env)
            try #require(names.tracks(in: list).count == songs.count && !names.top.loading)
            names.top.sel = 102; names.top.off = 100
            var part = names, done = names
            let full = covered(songs)
            let some = full.prefix(songs.count / 2).map { ($0.id, CatalogCover(small: $0.coverID ?? "", large: $0.largeCoverID ?? "")) }
            reduce(&part, .coversFound(CoverLanding(list: list, step: .found, covers: Dictionary(uniqueKeysWithValues: some))), Self.env)
            var end = CoverLanding(list: list, step: .ended)
            end.tracks = full
            reduce(&done, .coversFound(end), Self.env)
            try #require(done.tracks(in: list) == full && done.top == names.top)
            for phone in PocketSnapshotTests.phones where phone.name != "16" {
                let whole = CGRect(x: 0, y: 0, width: 300, height: PocketMeasures.phone.screenHeight)
                for (look, scheme) in [("white", ColorScheme.light), ("dark", ColorScheme.dark)] {
                    let first = try shots.shot(names, phone, scheme, art)
                    for (load, state) in [("names", names), ("part", part), ("done", done)] {
                        let picture = try shots.shot(state, phone, scheme, art), name = "\(phone.name)-\(what)-\(load)-\(look)"
                        try Self.save(picture, "list-first-\(name)")
                        let worst = try PixelDiff.worst(shots.part(picture, phone, whole), shots.part(first, phone, whole))
                        #expect(worst == 0, "\(name): \(worst)")
                    }
                }
            }
        }
    }

    static func save(_ image: CGImage, _ name: String) throws {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let png = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
    }

    /// At rest the fade's own layers draw nothing new: the square and a cover are as built.
    @Test func atRestTheStripIsAsBuilt() throws {
        let red = try #require(PocketSnapshotTests.solidImage(red: 1, green: 0, blue: 0))
        func pixels(_ image: CGImage?, fadesIn: Bool) throws -> [UInt8] {
            let art = CoverArt(image: image, notesSize: 51, softLayer: true, fadesIn: fadesIn)
            let view = VStack(spacing: 0) { art.frame(width: 160, height: 160).clipped(); art.reflection(side: 160, height: 58) }
            let renderer = ImageRenderer(content: view.background(Color.white))
            renderer.scale = 3
            let drawn = try #require(renderer.cgImage)
            return try #require(K3DRimTests.rgba(drawn, drawn.width, drawn.height))
        }
        for image in [nil, red] {
            let worst = try PixelDiff.worst(pixels(image, fadesIn: true), pixels(image, fadesIn: false))
            #expect(worst <= 1)
        }
    }
}

/// The fade itself, in a real window (`BrightnessFadeTests` says why).
@MainActor @Suite(.serialized, .windowTurn) struct ListFirstFadeTests {
    final class Model: ObservableObject { @Published var image: CGImage? }

    struct Scene: View {
        @ObservedObject var model: Model
        var body: some View {
            let art = CoverArt(image: model.image, notesSize: 51, softLayer: true, fadesIn: true)
            VStack(spacing: 0) {
                art.frame(width: 160, height: 160).clipped()
                art.reflection(side: 160, height: 58)
            }
            .background(Color.white)
        }
    }

    /// The cover comes over the whole square: no read is lighter than the square, as one with the
    /// white ground showing through would be. Part way it is between the two.
    @Test func aCoverFadesInOverTheSquareWithNoGap() async throws {
        #expect(CoverArt.softFadeTime == 0.2)
        CoverArt.softFadeTime = 2
        defer { CoverArt.softFadeTime = 0.2 }
        let red = try #require(PocketSnapshotTests.solidImage(red: 1, green: 0, blue: 0)), model = Model()
        let window = TestWindow.open(size: CGSize(width: 160, height: 218), Scene(model: model))
        defer { window.orderOut(nil); window.close() }
        try await BrightnessFadeTests.wait(1)
        /// Green at a tenth of the width: high in the square, 0 in the red cover.
        func green(_ image: CGImage) -> Int {
            guard let p = K3DRimTests.rgba(image, image.width, image.height) else { return -1 }
            return Int(p[(image.height / 3 * image.width + image.width / 10) * 4 + 1])
        }
        let square = green(try #require(CoverEdgeTests.windowImage(window)))
        let reads = try await BrightnessFadeTests.samples(window, until: 3) { model.image = red }
        #expect(square > 150 && reads.allSatisfy { green($0.image) <= square + 3 }, "square \(square)")
        #expect(green(try #require(reads.last).image) < 60)
        let mid = BrightnessFadeTests.judge(reads, "#1425 cover over the square", byOpacity: false, unproven: true,
                                            mid: { green($0.image) > 80 && green($0.image) < square - 20 },
                                            describe: { "green \(green($0.image))" })
        if let mid { try ListFirstSnapshotTests.save(mid.image, "list-first-fade-part-way") }
    }

    /// The half screen's panel on the phone, with one album's cover as Albums gives it.
    final class Row: ObservableObject { @Published var tracks: [ClasifyCore.Track] = [] }

    struct Half: View {
        @ObservedObject var row: Row
        let art: Artwork
        var listFirst = true
        var body: some View {
            MainArtPanel(tracks: row.tracks, listFirst: listFirst)
                .frame(width: 150, height: 225)
                .environment(\.pocketMeasures, .phone).environment(\.artwork, art)
        }
    }

    static func album(_ cover: String?) -> [ClasifyCore.Track] {
        [ClasifyCore.Track(id: "s", title: "Song", artist: "Artist", duration: 200, coverID: cover,
                           largeCoverID: cover.map { $0 + "L" }, coverUnknown: cover == nil)]
    }

    /// The half screen, at its own 0.6 s: the square, then the album's cover fades in over it. A turn
    /// to an album whose cover is on its way ends on the square, with nothing of the last cover.
    /// Back again, the cover shows. No read is darker than the square: the ink behind never shows.
    @Test func theHalfScreenFadesFromTheSquareAndTurnsBackToIt() async throws {
        #expect(MainArt.fade == 0.6)
        let red = try #require(PocketSnapshotTests.solidImage(red: 1, green: 0, blue: 0)), row = Row()
        row.tracks = Self.album(nil)
        let window = TestWindow.open(size: CGSize(width: 150, height: 225), Half(row: row, art: Artwork { _ in red }))
        defer { window.orderOut(nil); window.close() }
        try await BrightnessFadeTests.wait(1)
        let color = Self.color
        let square = color(try #require(CoverEdgeTests.windowImage(window)))
        #expect(square.green > 100, "square \(square)")
        func between(_ image: CGImage) -> Bool { color(image).green > 40 && color(image).green < square.green - 20 }
        var reads: [BrightnessFadeTests.Sample] = []
        for _ in 0..<3 where !reads.contains(where: { between($0.image) }) {  // a slow runner can miss 0.6 s
            row.tracks = Self.album(nil)
            try await BrightnessFadeTests.wait(1.5)
            #expect(abs(color(try #require(CoverEdgeTests.windowImage(window))).green - square.green) <= 3, "the square before the cover")
            reads = try await BrightnessFadeTests.samples(window, until: 1.5) { row.tracks = Self.album("red") }
            #expect(reads.allSatisfy { color($0.image).red >= square.red - 3 && color($0.image).green <= square.green + 3 }, "square \(square)")
            #expect(color(try #require(reads.last).image).green < 30, "the cover")
        }
        let mid = BrightnessFadeTests.judge(reads, "#1425 half screen, cover over the square", byOpacity: false, unproven: true,
                                            mid: { between($0.image) }, describe: { "\(color($0.image))" })
        if let mid { try ListFirstSnapshotTests.save(mid.image, "list-first-half-fade-part-way") }
        let away = try await BrightnessFadeTests.samples(window, until: 1.5) { row.tracks = Self.album(nil) }
        let end = color(try #require(away.last).image)
        #expect(away.allSatisfy { color($0.image).red >= square.red - 3 }, "to the square: \(away.map { color($0.image) })")
        #expect(abs(end.red - square.red) <= 3 && abs(end.green - square.green) <= 3, "the last cover stayed: \(end)")
        let back = try await BrightnessFadeTests.samples(window, until: 1.5) { row.tracks = Self.album("red") }
        #expect(color(try #require(back.last).image).green < 30, "back to the cover")
    }

    /// Red and green low at the left of the panel, under the gloss and beside the note.
    static func color(_ image: CGImage) -> (red: Int, green: Int) {
        guard let p = K3DRimTests.rgba(image, image.width, image.height) else { return (-1, -1) }
        let at = (image.height * 4 / 5 * image.width + image.width / 10) * 4
        return (Int(p[at]), Int(p[at + 1]))
    }

    /// From a red cover to a green one, red and green together stay 255 through the fade: the ink
    /// behind never shows. The Mac's panel (`listFirst` off) is only printed, not judged.
    @Test(arguments: [true, false]) func theHalfScreenGoesFromCoverToCoverWithNoInk(listFirst: Bool) async throws {
        let red = try #require(PocketSnapshotTests.solidImage(red: 1, green: 0, blue: 0))
        let green = try #require(PocketSnapshotTests.solidImage(red: 0, green: 1, blue: 0)), row = Row()
        row.tracks = Self.album("red")
        let art = Artwork { $0.hasPrefix("red") ? red : green }
        let window = TestWindow.open(size: CGSize(width: 150, height: 225), Half(row: row, art: art, listFirst: listFirst))
        defer { window.orderOut(nil); window.close() }
        try await BrightnessFadeTests.wait(1)
        let reads = try await BrightnessFadeTests.samples(window, until: 1.5) { row.tracks = Self.album("green") }
        print("#1425 half screen, cover to cover, listFirst \(listFirst): "
            + reads.map { String(format: "%.2f s ", $0.elapsed) + "\(Self.color($0.image))" }.joined(separator: "; "))
        let end = Self.color(try #require(reads.last).image)
        #expect(end.green > 240 && end.red < 15, "\(end)")
        guard listFirst else { return }
        #expect(reads.allSatisfy { Self.color($0.image).red + Self.color($0.image).green >= 235 })
    }
}
