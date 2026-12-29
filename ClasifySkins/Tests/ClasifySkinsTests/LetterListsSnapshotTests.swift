import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1473: the big letter of a fast wheel turn on Artists, Albums and Songs on the iPhone. It is
/// Cover Flow's box, in the middle of the list. Made-up names and drawn covers only. Pictures for
/// the MATCH at 3x:
/// `letter-lists-<phone>-<artists, albums, songs, after-fade or cover-flow>-<white or dark>.png`.
@Suite(.serialized) @MainActor struct LetterListsSnapshotTests {
    typealias Phone = PocketSnapshotTests.Phone
    static let lists: [(name: String, screen: Screen, x: CGFloat)] = [
        ("artists", .artists, 75), ("albums", .albums, 75), ("songs", .tracks(playlist: Playlist.songsID), 150),
    ]
    let shots = ArtistAlbumsSnapshotTests()

    /// 60 names, 5 for each of 12 letters, each an artist, an album and a song.
    func library() -> AppState {
        var s = PocketSnapshotTests().phoneLibrary()
        s.setupDone = true; s.newFastSpinOn = true; s.songsScope = .libraryOnly
        let words = ["Amber", "Beacon", "Copper", "Drift", "Ember", "Falcon", "Garden", "Harbor", "Island", "Juniper", "Kite", "Lantern"]
        let names = words.flatMap { w in ["Avenue", "Hours", "Lights", "Rooms", "Weather"].map { "\(w) \($0)" } }
        let songs = names.enumerated().map { i, name in
            Track(id: "p\(i)", title: name, artist: "The Paper Tides", duration: 200, coverID: "p\(i % 12)",
                  album: Album(id: "applemusic:album:p\(i)", name: name, artist: "The Paper Tides"))
        }
        s.library = [Playlist.libraryID, Playlist.songsID].map { Playlist(id: $0, name: "", tracks: songs) }
        s.loadedTracks = [Playlist.libraryID, Playlist.songsID]
        s.artists = names.enumerated().map { Playlist(id: "applemusic:artist:\($0.offset)", name: $0.element, tracks: []) }
        s.artistsLoaded = true
        for (i, artist) in s.artists.enumerated() {  // its cover, beside Artists
            s.library.append(Playlist(id: artist.id, name: "", tracks: [songs[i]]))
            s.loadedTracks.insert(artist.id)
        }
        s.current = nil; s.isPlaying = false
        return s
    }

    /// `screen` after a real turn: two full circles, then four steps, which jump two letters.
    func turned(_ screen: Screen) -> AppState {
        var s = library()
        s.stack = [Frame(screen: .main), Frame(screen: screen)]
        for i in 0..<34 {
            let now = 200 + Double(i) * 0.05
            _ = reduce(&s, .wheel(1), Dependencies(now: { now }, random: { _ in 0 }))
            if i == 29 { s.top.sel = 20; s.top.off = 18 }  // the letter shows; back from the list's end
        }
        if let row = s.halfRow { s.artRow = row; s.refreshArt() }  // the cover beside the list, as after its short wait
        return s
    }

    /// The box, in the screen's units, that holds every pixel in which the two pictures differ.
    func changed(_ a: CGImage, _ b: CGImage, _ phone: Phone) throws -> CGRect {
        let size = CGSize(width: 300, height: PocketMeasures.phone.screenHeight)
        let p = try shots.part(a, phone, CGRect(origin: .zero, size: size)), q = try shots.part(b, phone, CGRect(origin: .zero, size: size))
        let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
        let k = look.scale * 3
        let whole = CGRect(x: look.screen.minX * 3, y: look.screen.minY * 3, width: size.width * k, height: size.height * k).integral
        let w = Int(whole.width)
        var (minX, minY, maxX, maxY) = (Int.max, Int.max, -1, -1)
        for i in stride(from: 0, to: min(p.count, q.count), by: 4) where abs(Int(p[i]) - Int(q[i])) > 8 {
            let x = i / 4 % w, y = i / 4 / w
            (minX, minY, maxX, maxY) = (min(minX, x), min(minY, y), max(maxX, x), max(maxY, y))
        }
        try #require(maxX >= 0, "nothing changed")
        let (dx, dy) = (whole.minX - look.screen.minX * 3, whole.minY - look.screen.minY * 3)
        return CGRect(x: (CGFloat(minX) + dx) / k, y: (CGFloat(minY) + dy) / k,
                      width: CGFloat(maxX - minX + 1) / k, height: CGFloat(maxY - minY + 1) / k)
    }

    /// The box's color, on the lists and on Cover Flow: the built one, and in Dark the toast's grey.
    static func box(_ scheme: ColorScheme) -> (fill: UInt32, opacity: Double) {
        scheme == .dark ? (0x545d68, 0.74) : (0x1c2026, 0.78)
    }

    /// Is `with` drawn with the box's color: at each pixel of its left part, beside the letter, `fill`
    /// at `opacity` over the pixel of `without`. `x` and `y`: the box's middle.
    func boxHas(_ color: (fill: UInt32, opacity: Double), _ with: CGImage, _ without: CGImage, _ phone: Phone, x: CGFloat, y: CGFloat) throws -> Bool {
        let strip = CGRect(x: x - 27, y: y - 20, width: 8, height: 40)
        let p = try shots.part(with, phone, strip), under = try shots.part(without, phone, strip)
        try #require(p.count == under.count && !p.isEmpty)
        let fill: UInt32 = color.fill, opacity: Double = color.opacity
        let ink: [Double] = [Double(fill >> 16 & 0xff), Double(fill >> 8 & 0xff), Double(fill & 0xff)]
        return p.indices.allSatisfy { (i: Int) -> Bool in
            if i % 4 == 3 { return true }  // the alpha
            let ground: Double = Double(under[i]) * (1 - opacity)
            let want: Double = ink[i % 4] * opacity + ground
            return abs(Double(p[i]) - want) <= 3
        }
    }

    func save(_ image: CGImage, _ name: String) throws {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        try #require(png).write(to: URL(fileURLWithPath: dir).appendingPathComponent("letter-lists-\(name).png"))
    }

    /// The letter on each list, on both phones in White and Dark: the pictures. The box is
    /// measured: its color, 62 units, in the middle of the list, and nothing else on the screen changes.
    /// With no letter, each list has the pixels that it has with the switch off.
    @Test func theLetterIsInTheMiddleOfEachList() throws {
        let art = try shots.covers()
        for phone in PocketSnapshotTests.phones where phone.name != "16" {
            for (name, screen, x) in Self.lists {
                let s = turned(screen)
                #expect(s.listLetter != nil && s.top.off == s.top.sel, "\(name): a letter, its first row on top")
                var gone = s
                gone.letterUntil = 0
                var off = gone
                off.newFastSpinOn = false
                for (look, scheme) in [("white", ColorScheme.light), ("dark", .dark)] {
                    let picture = try shots.shot(s, phone, scheme, art), after = try shots.shot(gone, phone, scheme, art)
                    try save(picture, "\(phone.name)-\(name)-\(look)")
                    if name == "artists" { try save(after, "\(phone.name)-after-fade-\(look)") }
                    let whole = CGRect(x: 0, y: 0, width: 300, height: PocketMeasures.phone.screenHeight)
                    let a = try shots.part(after, phone, whole), b = try shots.part(shots.shot(off, phone, scheme, art), phone, whole)
                    #expect(a.count == b.count && PixelDiff.worst(a, b) == 0, "\(phone.name) \(name) \(look): today's pixels")
                    #expect(try boxHas(Self.box(scheme), picture, after, phone, x: x, y: 151.75), "\(phone.name) \(name) \(look): the box's color")
                    let box = try changed(picture, after, phone)
                    #expect(abs(box.midX - x) < 0.5 && abs(box.midY - 151.75) < 0.5, "\(phone.name) \(name) \(look) \(box)")
                    #expect(abs(box.width - 62) < 1 && abs(box.height - 62) < 1, "\(phone.name) \(name) \(look) \(box)")
                }
            }
        }
    }

    /// The box fades in over 0.15 s and out over 0.3 s, also on the iPhone (as in the store). #1491's soft
    /// fade, 0.3 s and 0.35 s, comes with `newFastSpinOn` only.
    @Test func theFadeOfTheBox() {
        #expect(LetterBox.fade(shows: true, soft: true) == .easeInOut(duration: 0.3))
        #expect(LetterBox.fade(shows: false, soft: true) == .easeInOut(duration: 0.35))
        #expect(LetterBox.fade(shows: true, soft: false) == .linear(duration: 0.15))
        #expect(LetterBox.fade(shows: false, soft: false) == .linear(duration: 0.3))
        #expect(library().features.letterThumb != nil && Features(.phone).letterThumb == nil && Features(.mac).letterThumb == nil && Features(.macStore).letterThumb == nil)
    }

    /// Cover Flow's box stays in its place, over the middle cover, 62 units, with the look's color.
    @Test func coverFlowsBoxDoesNotMove() throws {
        let art = try shots.covers(), m = PocketMeasures.phone
        for phone in PocketSnapshotTests.phones where phone.name != "16" {
            var s = library()
            s.stack = [Frame(screen: .main), Frame(screen: .coverFlow)]
            s.top.sel = 20
            var spin = s
            spin.letterUntil = 1
            let y = 19 + m.flowTop + m.flowSide / 2
            for (look, scheme) in [("white", ColorScheme.light), ("dark", .dark)] {
                let with = try shots.shot(spin, phone, scheme, art), without = try shots.shot(s, phone, scheme, art)
                try save(with, "\(phone.name)-cover-flow-\(look)")
                #expect(try boxHas(Self.box(scheme), with, without, phone, x: 150, y: y), "\(phone.name) \(look): the box's color")
                let box = try changed(with, without, phone)
                #expect(abs(box.midX - 150) < 0.5 && abs(box.midY - y) < 0.5, "\(phone.name) \(look) \(box)")
                #expect(abs(box.width - 62) < 1 && abs(box.height - 62) < 1, "\(phone.name) \(look) \(box)")
            }
        }
    }

    /// White and the Mac: the palette's box has the pixels of the one drawn before, over any ground.
    @Test func theWhiteBoxHasThePixelsOfTheBuiltOne() throws {
        func pixels(_ fill: Color) throws -> [UInt8] {
            let ground = LinearGradient(colors: [.white, .red, .green, .blue, .black], startPoint: .topLeading, endPoint: .bottomTrailing)
            let renderer = ImageRenderer(content: ground.frame(width: 80, height: 80)
                .overlay { RoundedRectangle(cornerRadius: 10).fill(fill).frame(width: 62, height: 62) })
            renderer.scale = 3
            let image = try #require(renderer.cgImage)
            return try #require(K3DRimTests.rgba(image, image.width, image.height))
        }
        let built = try pixels(Color(hex: 0x1c2026).opacity(0.78))
        for palette in [PocketPalette.white, .mac] {
            let now = try pixels(palette.letterBox)
            #expect(now.count == built.count && PixelDiff.worst(now, built) == 0)
        }
    }
}
