import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-328 (Jason, build 93): at the end of the middle cover's flight from Cover Flow to Now
/// Playing, Now Playing's cover showed lighter for about 4 frames. It was inside the layer that
/// fades in with the text, and that fade can end after the landing. Now, from the covers, the
/// cover is a layer of its own that does not fade; the text, the mark, the icons and the bottom
/// row still fade in as before. The fade's timing itself cannot be drawn by `ImageRenderer`.
extension PocketSnapshotTests {
    @Test func theLeapsCoverLayerDoesNotFade() {
        // From the covers (and on MENU back to them): two layers, and only the rest fades.
        #expect(PocketCoverFlow.nowLayers(leaping: true) == [.cover, .extras])
        #expect(!PocketCoverFlow.nowLayerFades(.cover, leaping: true))
        #expect(PocketCoverFlow.nowLayerFades(.extras, leaping: true))
        // From the song panel: one layer that fades in as before (card AH).
        #expect(PocketCoverFlow.nowLayers(leaping: false) == [.all])
        #expect(PocketCoverFlow.nowLayerFades(.all, leaping: false))
    }

    /// The two layers over each other draw the same Now Playing as the one layer, on the Mac and
    /// on the phone, and the cover layer has the cover and nothing else.
    @Test func theTwoNowLayersDrawTheOneLayersScreen() throws {
        let red = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        var s = sampleState()
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: "spotify:track:2")
        s.isPlaying = true
        s.t = 61
        s.stack += [Frame(screen: .now)]
        for (name, m) in [("mac", PocketMeasures()), ("phone", PocketMeasures.phone)] {
            func shot(_ view: some View) throws -> Snapshot {
                let content = view.frame(width: Pocket.screenWidth, height: 206, alignment: .topLeading)
                    .background(Color.white)
                    .clipped()
                    .environment(\.artwork, Artwork { _ in red })
                    .environment(\.pocketMeasures, m)
                let renderer = ImageRenderer(content: content)
                renderer.scale = CGFloat(Snapshot.scale)
                return Snapshot(bitmap: NSBitmapImageRep(cgImage: try #require(renderer.cgImage)))
            }
            func now(_ part: PocketNowPlaying.Part) -> some View {
                PocketNowPlaying(state: s, input: { _ in }, part: part).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            let one = try shot(now(.all))
            let two = try shot(ZStack(alignment: .topLeading) { now(.cover); now(.extras) })
            let cover = try shot(now(.cover))
            var differ = 0
            for y in stride(from: 0, to: 206, by: 2) {
                for x in stride(from: 0, to: Int(Pocket.screenWidth), by: 2) {
                    let p = one.rgb(x, y), q = two.rgb(x, y)
                    if abs(p.r - q.r) > 2 || abs(p.g - q.g) > 2 || abs(p.b - q.b) > 2 { differ += 1 }
                }
            }
            #expect(differ == 0, "\(name): \(differ) points differ")
            // The cover's middle is red in the cover layer.
            let mid = (Int(m.nowCoverLeft + m.nowCoverSide / 2), Int(m.nowCoverTop + m.nowCoverSide / 2))
            #expect(cover.rgb(mid.0, mid.1).r > cover.rgb(mid.0, mid.1).g + 40, "\(name) cover \(cover.rgb(mid.0, mid.1))")
            // The shuffle and repeat icons at the top right are in the one layer, not in the cover layer.
            func iconInk(_ shot: Snapshot) -> Int {
                var ink = 0
                for y in 5...22 { for x in 240...290 where min(shot.rgb(x, y).r, shot.rgb(x, y).g, shot.rgb(x, y).b) < 230 { ink += 1 } }
                return ink
            }
            #expect(iconInk(one) > 10, "\(name): the icons are in the one layer")
            #expect(iconInk(cover) == 0, "\(name): the icons are not in the cover layer")
        }
    }
}
