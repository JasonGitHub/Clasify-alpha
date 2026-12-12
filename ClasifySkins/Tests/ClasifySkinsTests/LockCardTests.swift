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
    func renderLock(_ content: LockCardContent, _ name: String, width: Int = 361,
                    key: @escaping (LockCard.Key, AnyView) -> AnyView = { $1 }) throws -> Snapshot {
        let card = LockCard(content: content, still: Self.lockAt, key: key)
            .frame(width: CGFloat(width), height: LockCard.size.height)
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
        // The card is dark at its corner and at the wheel's center; the screen is lit between
        // the title bar and the title.
        #expect(shot.isDark(2, 2), "\(name): card")
        // The wheel is 122 at the right; the screen stretches between 12 and the wheel's gap.
        #expect(shot.isDark(width - 12 - 61, 75), "\(name): wheel center")
        #expect(shot.isLight(width - 151, 30), "\(name): screen")
        // The time bar's blue fill, 67 of 222 seconds in.
        #expect(shot.isBlue(55, 126), "\(name): bar fill")
        #expect(shot.isLight(width - 190, 126), "\(name): bar track")
        return shot
    }

    @Test func theLockCardPlayingWithItsCover() throws {
        let busy = try #require(Self.busyCover())
        let cover = try #require(LockCardContent.thumbnail(of: busy))
        // The iPhone 16's card and the Pro Max's, whose screen is wider.
        for (width, phone) in [(361, "16"), (408, "pro-max")] {
            let shot = try renderLock(lockContent(cover: cover), "playing-\(phone)", width: width)
            let c = shot.rgb(41, 55)  // inside the tilted cover
            #expect(c.r > 170 && c.g < 150 && c.b < 120, "cover \(c)")
        }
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
