import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #828 (Jason 11:31 and 11:37 JST 12-14): the iPhone's bigger Cover Flow, 161.3 unit covers at
/// 24.3, and one reflection for it and Now Playing: 54.5 / 150 of the side, 0.35 to 0. Pictures for Designer 2's MATCH at the SE and the Pro Max:
/// `phone-<phone>-big-flow-<screen>.png` (the strip, the big letter, the song panel, Now Playing) and
/// `phone-big-flow-leap-frames.png` (the flight to Now Playing at 0, 0.5 and 1).
extension PocketSnapshotTests {
    /// The point of the phone's picture at `x`, `y` units in the list, under the 19 unit title bar.
    func listPoint(_ phone: Phone, x: CGFloat, y: CGFloat) -> (x: Int, y: Int) {
        let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
        return (Int(look.screen.minX + x * look.scale), Int(look.screen.minY + (19 + y) * look.scale))
    }

    /// The phone's library with its albums only in Cover Flow: Clouds, the third, is red.
    func flowLibrary() -> AppState {
        var s = phoneLibrary()
        s.library.removeAll { $0.id.hasPrefix("spotify:playlist:") }
        return s
    }

    @Test func theBiggerCoverFlowOnThePhone() throws {
        let red = try #require(Self.solidImage(red: 1, green: 0, blue: 0))
        let blue = try #require(Self.solidImage(red: 0, green: 0, blue: 1))
        let art = Artwork { $0 == "c2" ? red : blue }
        let m = PocketMeasures.phone
        for phone in Self.phones where phone.name != "16" {
            var s = flowLibrary()
            s.stack = [Frame(screen: .main), Frame(screen: .coverFlow)]
            s.top.sel = 2  // Clouds: the red cover
            let strip = try renderPhone(s, phone, "big-flow-strip", artwork: art)
            // The middle cover, red, centered on its new place.
            let mid = listPoint(phone, x: 150, y: m.flowTop + m.flowSide / 2)
            let middle = strip.rgb(mid.x, mid.y)
            #expect(middle.r > 200 && middle.b < 60, "\(phone.name) middle \(middle)")
            // Its edges: red just inside the new 161.3 side, which the old 144 side did not reach.
            let edge = listPoint(phone, x: 150 + 161.3 / 2 - 2, y: m.flowTop + m.flowSide / 2)
            #expect(strip.rgb(edge.x, edge.y).r > 200, "\(phone.name) edge \(strip.rgb(edge.x, edge.y))")
            // The reflection under it: 0.35 at its top, red over the glass.
            let under = listPoint(phone, x: 150, y: m.flowTop + m.flowSide + 4)
            let reflection = strip.rgb(under.x, under.y)
            #expect(reflection.r - reflection.b > 40, "\(phone.name) reflection \(reflection)")

            var spin = s
            spin.letterUntil = 1
            let letter = try renderPhone(spin, phone, "big-flow-letter", artwork: art)
            // The box's top left corner (the letter is white in its middle), as on the Mac.
            let box = listPoint(phone, x: 150 - 31 + 6, y: m.flowTop + m.flowSide / 2 - 31 + 6)
            #expect(letter.isDark(box.x, box.y), "\(phone.name) letter box \(letter.rgb(box.x, box.y))")
            #expect(!strip.isDark(box.x, box.y))

            var panel = s
            panel.stack.append(Frame(screen: .albumPanel(album: "applemusic:album:2")))
            panel.top.sel = 1
            try renderPhone(panel, phone, "big-flow-panel", artwork: art)

            // Now Playing with the red cover: the same 0.35 to 0 reflection (Jason 11:37 JST 12-14).
            var now = s
            now.stack = [Frame(screen: .main), Frame(screen: .now)]
            now.t = 60
            try renderPhone(now, phone, "big-flow-now", artwork: art)
        }

        // The flight to Now Playing, at the phone's measures, in screen units: the strip's middle
        // cover with its reflection at 0, Now Playing's cover and reflection at 1.
        var s = flowLibrary()
        s.stack = [Frame(screen: .main), Frame(screen: .coverFlow)]
        s.top.sel = 2
        let frames = HStack(spacing: 8) {
            ForEach([0.0, 0.5, 1.0], id: \.self) { leap in
                ZStack(alignment: .topLeading) {
                    CoverFlowStrip(albums: s.albums, covers: s.albumCovers, pos: 2, hidesMiddleCover: leap > 0)
                        .opacity(max(0, 1 - leap * PocketCoverFlow.leapTime / 0.25))
                    CoverLeap(leap: leap, image: red)
                }
                .frame(width: Pocket.screenWidth, height: m.screenHeight - 19, alignment: .topLeading)
                .background(Color.white)
                .clipped()
            }
        }
        .environment(\.artwork, art)
        .environment(\.pocketMeasures, m)
        let renderer = ImageRenderer(content: frames)
        renderer.scale = CGFloat(Snapshot.scale)
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("phone-big-flow-leap-frames.png"))
        }
        let shot = Snapshot(bitmap: bitmap)
        // At 0 the red cover is the strip's middle one; at 1 it sits on Now Playing's cover.
        let start = shot.rgb(150, Int(m.flowTop + m.flowSide / 2))
        #expect(start.r > 200 && start.b < 60, "leap 0 \(start)")
        let landed = shot.rgb(2 * (Int(Pocket.screenWidth) + 8) + 60, 70)
        #expect(landed.r > 200 && landed.b < 60, "leap 1 \(landed)")
    }
}
