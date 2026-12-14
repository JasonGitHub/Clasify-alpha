import AppKit
import ClasifyCore
import Foundation
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-224: the lock screen card, drawn for Designer 2's MATCH (`lock-card-*.png` in
/// `SNAPSHOT_DIR`), and its content's 4 KB budget. The pictures draw the time and the bar
/// still, with the built bar: on the phone, the system's timer bar takes the bar's place.
extension PocketSnapshotTests {
    static let lockAt = Date(timeIntervalSinceReferenceDate: 800_000_000)

    /// A 600 pixel cover with stripes and a gradient, so its JPEG is not trivially small.
    static func busyCover() -> CGImage? {
        let side = 600
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.setFillColor(CGColor(srgbRed: 0.85, green: 0.35, blue: 0.2, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        for i in stride(from: 0, to: side, by: 24) {
            context.setFillColor(CGColor(srgbRed: 0.95, green: 0.75, blue: 0.3, alpha: 0.5))
            context.fill(CGRect(x: i, y: 0, width: 8, height: side / 3))
        }
        return context.makeImage()
    }

    func lockContent(title: String = "Feel Good Inc.", playing: Bool = true, cover: Data? = nil) -> LockCardContent {
        LockCardContent(title: title, artist: "Gorillaz", album: "Demon Days", position: 3, count: 12,
                        playing: playing, elapsed: 67, duration: 222, at: Self.lockAt, cover: cover)
    }

    @discardableResult
    func renderLock(_ content: LockCardContent, _ name: String, width: Int = 361, scheme: ColorScheme = .light,
                    sharpCover: CGImage? = nil,
                    key: @escaping (LockCard.Key, AnyView) -> AnyView = { $1 }) throws -> Snapshot {
        let card = LockCard(content: content, sharpCover: sharpCover, still: Self.lockAt, key: key)
            .frame(width: CGFloat(width), height: LockCard.size.height)
            .environment(\.colorScheme, scheme)
        let renderer = ImageRenderer(content: card)
        renderer.scale = CGFloat(Snapshot.scale)
        let image = try #require(renderer.cgImage)
        #expect(image.width == width * Snapshot.scale)
        #expect(image.height == Int(LockCard.size.height) * Snapshot.scale)
        let bitmap = NSBitmapImageRep(cgImage: image)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("lock-card-\(name).png"))
        }
        let shot = Snapshot(bitmap: bitmap)
        // The card is dark at its corner and at the wheel's center; the screen is lit above the
        // title (CLA-263: no title bar).
        #expect(shot.isDark(2, 2), "\(name): card")
        // The wheel is 122 at the right; the screen stretches between 12 and the wheel's gap.
        #expect(shot.isDark(width - 12 - 61, 75), "\(name): wheel center")
        #expect(shot.isLight(width - 151, 30), "\(name): screen")
        // The time bar's blue fill, 67 of 222 seconds in: the bar's middle is 11 + 5 above the
        // screen's bottom (CLA-263).
        #expect(shot.isBlue(55, 122), "\(name): bar fill")
        #expect(shot.isLight(width - 190, 122), "\(name): bar track")
        return shot
    }

    /// CLA-263 MATCH: the iPhone 16's card and the Pro Max's, whose screen is wider, in light
    /// and dark mode, playing and paused (`lock-card-<state>-<phone>-<mode>.png`).
    @Test func theLockCardWithItsCover() throws {
        let busy = try #require(Self.busyCover())
        let cover = try #require(LockCardContent.thumbnail(of: busy))
        for (width, phone) in [(361, "16"), (408, "pro-max")] {
            for (scheme, mode) in [(ColorScheme.light, "light"), (.dark, "dark")] {
                for playing in [true, false] {
                    let name = "\(playing ? "playing" : "paused")-\(phone)-\(mode)"
                    let shot = try renderLock(lockContent(playing: playing, cover: cover), name, width: width, scheme: scheme)
                    let c = shot.rgb(45, 60)  // inside the tilted cover
                    #expect(c.r > 170 && c.g < 150 && c.b < 120, "\(name): cover \(c)")
                }
            }
        }
    }

    /// CLA-263 (Jason: "Why the corner feels rough"): the screen's edge is a filled #2a2a2a
    /// rounded rect, 12 points, with the glass inside it clipped at 10.5. Drawn at 8x, no pixel
    /// past the glass's rim is lighter than the edge, at all 4 corners (`lock-card-corners-8x.png`).
    @Test func theLockScreenCornersShowNoLightPixels() throws {
        let width = 361, scale = 8
        let card = LockCard(content: lockContent(), still: Self.lockAt)
            .frame(width: CGFloat(width), height: LockCard.size.height)
        let renderer = ImageRenderer(content: card)
        renderer.scale = CGFloat(scale)
        let image = try #require(renderer.cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("lock-card-corners-8x.png"))
        }
        // The pixels as 8-bit sRGB, as the PNG stores them: `NSBitmapImageRep.colorAt` reads the
        // renderer's own color space, where #2a2a2a comes back near 55.
        let w = image.width, h = image.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try #require(CGContext(
                data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        // Row 0 of the buffer is the picture's top row.
        func level(_ x: Int, _ y: Int) -> Int {
            let i = (y * w + x) * 4
            return Int(max(bytes[i], bytes[i + 1], bytes[i + 2]))
        }
        // The screen: 12 from the card's left, top and bottom, and 12 + 122 + 12 from its right.
        let screen = CGRect(x: 12, y: 12, width: CGFloat(width - 12 - 12 - 122 - 12), height: LockCard.screenHeight)
        let r = LockCard.corner, rim = LockCard.corner - LockCard.edge
        var checked = 0, edge = 0
        for (cx, cy, dx, dy) in [(screen.minX + r, screen.minY + r, -1.0, -1.0), (screen.maxX - r, screen.minY + r, 1, -1),
                                 (screen.minX + r, screen.maxY - r, -1, 1), (screen.maxX - r, screen.maxY - r, 1, 1)] {
            // Every pixel in the corner's 12 x 12 square, by its center's distance from the arc's center.
            for i in 0..<(Int(r) * scale) {
                for j in 0..<(Int(r) * scale) {
                    let px = (Double(i) + 0.5) / Double(scale), py = (Double(j) + 0.5) / Double(scale)
                    let x = cx + dx * px, y = cy + dy * py
                    let d = (px * px + py * py).squareRoot()
                    // Past the glass's anti-aliased rim (a quarter point), up to the card.
                    guard d > rim + 0.25 else { continue }
                    let v = level(Int(x * Double(scale)), Int(y * Double(scale)))
                    checked += 1
                    #expect(v <= 0x2a + 2, "corner (\(dx), \(dy)): \(v) at \(x), \(y)")
                    if d < r - 0.25, abs(v - 0x2a) <= 2 { edge += 1 }
                }
            }
        }
        #expect(checked > 1000)
        #expect(edge > 200, "the edge shows at the corners: \(edge) pixels")
    }

    /// CLA-240 step B: the card draws the sharp cover from the App Group file, here with no
    /// thumbnail at all (`lock-card-sharp-cover.png`), and the thumbnail when there is no file.
    @Test func theLockCardDrawsTheSharpCover() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let busy = try #require(Self.busyCover())
        let written = try #require(LockCoverFile.write(busy, coverID: "large-1", in: folder))
        let sharp = try #require(LockCoverFile.read(written.name, in: folder))
        #expect(sharp.width == LockCoverFile.side && sharp.height == LockCoverFile.side)
        let shot = try renderLock(lockContent(), "sharp-cover", sharpCover: sharp)
        let c = shot.rgb(45, 60)  // inside the tilted cover: the cover, not the notes placeholder
        #expect(c.r > 170 && c.g < 150 && c.b < 120, "sharp cover \(c)")
    }

    /// CLA-240 step B: one cover file at a time, named by its cover ID, read back by that name.
    @Test func theLockCoverFileKeepsOneFile() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let files = { try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() }
        let busy = try #require(Self.busyCover())
        #expect(LockCoverFile.name(for: "a") == LockCoverFile.name(for: "a"))
        #expect(LockCoverFile.name(for: "a") != LockCoverFile.name(for: "b"))
        let first = try #require(LockCoverFile.write(busy, coverID: "a", in: folder))
        #expect(first.name == LockCoverFile.name(for: "a") && first.bytes > 0)
        try "other".write(to: folder.appendingPathComponent("keep.txt"), atomically: true, encoding: .utf8)
        let second = try #require(LockCoverFile.write(busy, coverID: "b", in: folder))
        #expect(try files() == [second.name, "keep.txt"].sorted())  // the last song's file went
        #expect(LockCoverFile.read(first.name, in: folder) == nil)
        #expect(LockCoverFile.read(second.name, in: folder) != nil)
        #expect(LockCoverFile.read("../keep.txt", in: folder) == nil)
        LockCoverFile.clear(in: folder)
        #expect(try files() == ["keep.txt"])  // only cover files go
    }

    @Test func theLockStateWithACoverFileStaysUnderFourKilobytes() throws {
        let busy = try #require(Self.busyCover())
        let real = try #require(LockCardContent.thumbnail(of: busy))
        let long = String(repeating: "👨‍👩‍👧‍👦", count: 300)
        let card = LockCardContent(title: long, artist: long, album: long, position: 999, count: 9999, playing: true,
                                   elapsed: 1, duration: 2, at: Self.lockAt, cover: real,
                                   coverFile: LockCoverFile.name(for: String(repeating: "x", count: 500)), screen: .white)
        #expect(try JSONEncoder().encode(card).count < 4096)
        // A card from before step B (no coverFile) still decodes.
        let old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(lockContent())) as? [String: Any]
        let decoded = try JSONDecoder().decode(LockCardContent.self, from: JSONSerialization.data(withJSONObject: try #require(old)))
        #expect(decoded.coverFile == nil)
    }

    @Test func theLockCardPausedWithNoCover() throws {
        let shot = try renderLock(lockContent(playing: false), "paused-no-cover")
        let c = shot.rgb(41, 55)  // the notes placeholder's blue-grey
        #expect(c.b > c.r && c.r > 150, "placeholder \(c)")
    }

    @Test func theLockCardCutsALongTitle() throws {
        try renderLock(lockContent(title: "Hana & the Static Orchestra of the Night (Extended Mix)"), "long-title")
    }

    @Test func theLockCardWrapsEachWheelButton() throws {
        var wrapped: Set<LockCard.Key> = []
        try renderLock(lockContent(), "keys") { key, label in
            wrapped.insert(key)
            return label
        }
        #expect(wrapped == Set(LockCard.Key.allCases))
    }

    /// CLA-241: each key held, with the app's wheel press spot (`lock-card-pressed-<key>.png`, for
    /// Designer 2's MATCH). The ring beside the held key darkens; the center, the far key and the
    /// screen stay as they are.
    @Test func theLockCardShowsAHeldKey() throws {
        let width = 361
        // The wheel's top left on the card: 12 from the right, centred in the 126 point row.
        let wheel = CGPoint(x: CGFloat(width - 12) - LockCard.wheel, y: 12 + (126 - LockCard.wheel) / 2)
        func spot(_ x: CGFloat, _ y: CGFloat) -> (Int, Int) { (Int(wheel.x + x), Int(wheel.y + y)) }
        let rest = try renderLock(lockContent(), "rest")
        // CLA-270: the center is the card's color; the ring is lighter (#3c3c3c to #303030).
        let middle = spot(61, 61), ring = spot(61, 32)
        #expect(rest.rgb(middle.0, middle.1) == rest.rgb(2, 2), "the center is the card's color")
        #expect(rest.rgb(ring.0, ring.1).r > rest.rgb(2, 2).r + 12, "the ring is lighter than the card")
        // The center is 0.357 of the wheel (radius 21.8): a point at radius 23 is on the ring.
        let edge = spot(61 + 23, 61)
        #expect(rest.rgb(edge.0, edge.1).r > rest.rgb(2, 2).r + 12, "the ring starts at radius 21.8")
        // A ring point beside each glyph, and a ring point past the spot's fade (69 points).
        let beside: [LockCard.Key: (Int, Int)] = [.prev: spot(16.5, 71), .next: spot(105.5, 71), .playPause: spot(75, 105.5)]
        let far: [LockCard.Key: (Int, Int)] = [.prev: spot(105.5, 71), .next: spot(16.5, 71), .playPause: spot(45, 30)]
        for (held, name) in [(LockCard.Key.prev, "prev"), (.playPause, "play-pause"), (.next, "next")] {
            let shot = try renderLock(lockContent(), "pressed-\(name)") { key, label in
                key == held ? AnyView(LockCard.keyLook(label, pressed: true, at: key)) : label
            }
            let (x, y) = try #require(beside[held]), (fx, fy) = try #require(far[held])
            #expect(shot.rgb(x, y).r < rest.rgb(x, y).r - 4, "\(name): the ring darkens beside the key")
            #expect(shot.rgb(fx, fy) == rest.rgb(fx, fy), "\(name): far from the key")
            #expect(shot.rgb(middle.0, middle.1) == rest.rgb(middle.0, middle.1), "\(name): the center covers the spot")
            #expect(shot.rgb(width - 151, 30) == rest.rgb(width - 151, 30), "\(name): the screen")
            // Outside the wheel's circle, at its box's corner: the card, unchanged.
            let corner = spot(4, 4)
            #expect(shot.rgb(corner.0, corner.1) == rest.rgb(corner.0, corner.1), "\(name): outside the wheel")
        }
    }

    @Test func theLockThumbnailFitsItsBudgetAndDecodes() throws {
        let busy = try #require(Self.busyCover())
        let data = try #require(LockCardContent.thumbnail(of: busy))
        #expect(LockCardContent.coverFits(data))
        let image = try #require(lockContent(cover: data).coverImage)
        #expect(image.width >= 72 && image.width <= 120 && image.width == image.height)
    }

    @Test func theLockStateStaysUnderFourKilobytes() throws {
        // The worst cases: three-byte characters, a family emoji of 7 scalars (25 bytes), and
        // control characters that JSON writes as "\u001f"; with the largest cover whose base64 is
        // all "/", which JSON writes as "\/".
        let cover = Data(repeating: 0xff, count: 1050)
        #expect(LockCardContent.coverFits(cover))
        for unit in ["音", "👨‍👩‍👧‍👦", "\u{1f}", "/\"", "a"] {
            let long = String(repeating: unit, count: 300)
            let content = LockCardContent(title: long, artist: long, album: long, position: 999, count: 9999,
                                          playing: true, elapsed: 1, duration: 2, at: Self.lockAt, cover: cover)
            #expect(content.cover == cover)
            #expect(!content.title.isEmpty && content.title.count < long.count)
            #expect(content.title.unicodeScalars.count % unit.unicodeScalars.count == 0, "cut at a whole character")
            let size = try JSONEncoder().encode(content).count
            #expect(size < 4096, "\(unit.unicodeScalars.map(\.value)): \(size) bytes")
        }
        // CTO on #731: a real thumbnail of a busy cover, with the longest texts, fits too.
        let busy = try #require(Self.busyCover())
        let real = try #require(LockCardContent.thumbnail(of: busy))
        let long = String(repeating: "👨‍👩‍👧‍👦", count: 300)
        let card = LockCardContent(title: long, artist: long, album: long, position: 999, count: 9999,
                                   playing: true, elapsed: 1, duration: 2, at: Self.lockAt, cover: real)
        #expect(card.cover == real)
        #expect(try JSONEncoder().encode(card).count < 4096)
        #expect(LockCardContent.cut("Feel Good Inc.") == "Feel Good Inc.")
        // A cover over the budget is dropped, and the card shows the placeholder.
        let big = LockCardContent(title: "", artist: "", album: "", position: 0, count: 0, playing: false, elapsed: 0,
                                  duration: 0, at: Self.lockAt, cover: Data(count: LockCardContent.maxCoverBytes + 1))
        #expect(big.cover == nil)
        // So is one under 2000 bytes whose escaped base64 is over the budget.
        #expect(!LockCardContent.coverFits(Data(repeating: 0xff, count: LockCardContent.maxCoverBytes)))
    }

    @Test func theLockTimeMovesOnlyWhilePlaying() {
        let later = Self.lockAt.addingTimeInterval(10)
        #expect(lockContent().elapsed(at: later) == 77)
        #expect(lockContent(playing: false).elapsed(at: later) == 67)
        #expect(lockContent().elapsed(at: Self.lockAt.addingTimeInterval(1000)) == 222)
        let range = lockContent().playRange
        #expect(range.lowerBound == Self.lockAt.addingTimeInterval(-67))
        #expect(range.upperBound == Self.lockAt.addingTimeInterval(155))
    }
}

/// CLA-224: the card's content is the song that plays now, as Now Playing shows it.
@MainActor @Test func theLockCardShowsTheSongThatPlaysNow() throws {
    var state = AppState()
    #expect(LockCardContent.now(in: state, at: .now, cover: nil) == nil)  // no song: no card
    let album = Album(id: "a1", name: "Demon Days", artist: "Gorillaz")
    let tracks = (1...12).map { Track(id: "t\($0)", title: "Song \($0)", artist: "Gorillaz", duration: 200, coverID: "c\($0)", album: album) }
    state.library = [Playlist(id: "p1", name: "Mix", tracks: tracks)]
    state.current = TrackRef(playlist: "p1", track: "t3")
    state.isPlaying = true
    state.t = 67
    let at = Date(timeIntervalSinceReferenceDate: 1000)
    let card = try #require(LockCardContent.now(in: state, at: at, cover: nil))
    #expect(card.title == "Song 3" && card.artist == "Gorillaz" && card.album == "Demon Days")
    #expect(card.position == 3 && card.count == 12 && card.playing && card.elapsed == 67 && card.duration == 200 && card.at == at)
    #expect(LockCardContent.coverID(in: state) == "c3")
    state.isPlaying = false
    #expect(LockCardContent.now(in: state, at: at, cover: nil)?.playing == false)
}
