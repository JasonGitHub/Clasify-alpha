import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-306 (Jason 09:20 JST 12-15): a finger on the iPhone's Cover Flow strip. Real-size
/// pictures (2x and 1x) of the SE and the Pro Max for Designer 2's MATCH: the strip at rest
/// after a snap, mid-drag between two covers, and the song panel that a tap on the middle
/// cover opens (`phone-<phone>-cla306-<rest|mid-drag|panel>.png`, `...-1x.png`). Then a
/// flick's frames on the Pro Max (`phone-pro-max-cla306-flick-<n>.png`) and their list
/// (`cla306-flick-frames.txt`): every frame has a cover in the middle, and the covers keep
/// their order.
extension PocketSnapshotTests {
    /// Twelve albums, each cover one plain color, so a picture tells which album is where.
    static let flowColors: [(CGFloat, CGFloat, CGFloat)] = [
        (0.85, 0.2, 0.2), (0.2, 0.7, 0.25), (0.2, 0.3, 0.85), (0.9, 0.75, 0.15), (0.6, 0.2, 0.75), (0.15, 0.75, 0.75),
        (0.95, 0.5, 0.1), (0.45, 0.45, 0.45), (0.9, 0.4, 0.65), (0.35, 0.2, 0.1), (0.55, 0.8, 0.2), (0.1, 0.1, 0.4),
    ]

    func swipeLibrary() -> (AppState, Artwork) {
        var s = phoneLibrary()
        // Names A to L, so the name sort keeps this order ("Album 10" sorts before "Album 2").
        let tracks = (0..<12).map { i in
            let letter = String(UnicodeScalar(UInt8(65 + i)))
            return Track(id: "f\(i)", title: "Song \(letter)", artist: "Artist \(letter)", duration: 200, coverID: "f\(i)",
                         album: Album(id: "applemusic:album:f\(i)", name: "Album \(letter)", artist: "Artist \(letter)"))
        }
        s.library[0].tracks = tracks
        if let i = s.library.firstIndex(where: { $0.id == Playlist.libraryID }) { s.library[i].tracks = tracks }
        s.current = nil; s.isPlaying = false
        s.coverFlowShows = .albumsOnly  // the albums only: no playlist covers between them
        s.refreshArt()
        s.stack = [Frame(screen: .main), Frame(screen: .coverFlow)]
        s.top.sel = 5
        let images = Self.flowColors.map { Self.solidImage(red: $0.0, green: $0.1, blue: $0.2) }
        let art = Artwork { id in
            guard id.hasPrefix("f"), let i = Int(id.dropFirst()), images.indices.contains(i) else { return nil }
            return images[i]
        }
        return (s, art)
    }

    /// The reducer, as the phone runs it, at time `now`.
    func flow(_ s: inout AppState, _ actions: Action..., now: Double = 100) {
        let env = Dependencies(now: { now }, random: { _ in 0 })
        for action in actions { _ = reduce(&s, action, env) }
    }

    @Test func theStripRestsMovesWithTheFingerAndOpensThePanel() throws {
        let (base, art) = swipeLibrary()
        #expect(base.coverFlowAlbums.count == 12)
        var rest = base
        flow(&rest, .flowDrag(travel: 0), .flowDrag(travel: 1.3), .flowLift(velocity: 0))
        #expect(rest.flowGesture == nil && rest.top.sel == 4)  // 5 - 1.3 = 3.7: the nearest is 4
        var mid = base
        flow(&mid, .flowDrag(travel: 0), .flowDrag(travel: 0.5))  // half way between 4 and 5
        #expect(mid.flowShownPos(at: 0) == 4.5)
        var panel = base
        flow(&panel, .flowDrag(travel: 0), .flowLift(velocity: 0), .flowTap(index: 5))
        guard case .albumPanel = panel.top.screen else { Issue.record("the middle tap opens the panel"); return }
        for phone in Self.phones where phone.name != "16" {
            for (name, s) in [("rest", rest), ("mid-drag", mid), ("panel", panel)] {
                try renderPhone(s, phone, "cla306-\(name)", artwork: art)
                try savePhone1x(s, phone, "cla306-\(name)", artwork: art)
            }
        }
    }

    @Test func aFlicksFramesAlwaysShowACoverInTheMiddleInOrder() throws {
        let (base, art) = swipeLibrary()
        let phone = try #require(Self.phones.first { $0.name == "pro-max" })
        let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
        let m = PocketMeasures.phone
        guard case .coast(let coast) = CoverFlowSwipe.release(pos: 2, velocity: 14, count: 12) else {
            Issue.record("a flick coasts"); return
        }
        // The middle of the strip's middle cover, on the phone.
        let x = Int(look.screen.minX + Pocket.screenWidth / 2 * look.scale)
        let y = Int(look.screen.minY + (19 + m.flowTop + m.flowSide * 0.3) * look.scale)
        var lines = ["frame time(s) pos middle-album seen-album"], seen: [Int] = []
        let frames = Int((coast.duration * 60).rounded(.up))
        for frame in stride(from: 0, through: frames, by: 3) {
            let t = min(Double(frame) / 60, coast.duration)
            let pos = coast.pos(at: t)
            var s = base
            s.flowGesture = .drag(start: pos, travel: 0)  // the strip drawn at the coast's place
            s.top.sel = Int(pos.rounded())
            let shot = try renderPhone(s, phone, "cla306-flick-\(frame)", artwork: art)
            let c = shot.rgb(x, y)
            // The album whose color is nearest to the middle pixel: never the empty background.
            let near = Self.flowColors.indices.min { a, b in
                Self.distance(c, Self.flowColors[a]) < Self.distance(c, Self.flowColors[b])
            }!
            #expect(Self.distance(c, Self.flowColors[near]) < 60, "frame \(frame): a cover in the middle \(c)")
            lines.append(String(format: "%d %.3f %.3f %d %d", frame, t, pos, Int(pos.rounded()), near))
            seen.append(near)
        }
        // The covers come to the middle in their order, never back.
        #expect(zip(seen, seen.dropFirst()).allSatisfy { $0 <= $1 }, "\(seen)")
        #expect(seen.last == coast.target)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
            try lines.joined(separator: "\n").write(toFile: dir + "/cla306-flick-frames.txt", atomically: true, encoding: .utf8)
        }
    }

    static func distance(_ c: (r: Int, g: Int, b: Int), _ color: (CGFloat, CGFloat, CGFloat)) -> Double {
        let d = [Double(c.r) - color.0 * 255, Double(c.g) - color.1 * 255, Double(c.b) - color.2 * 255]
        return (d[0] * d[0] + d[1] * d[1] + d[2] * d[2]).squareRoot()
    }
}
