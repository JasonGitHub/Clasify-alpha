import ClasifyCore
import CoreGraphics
import Foundation
import Testing

@testable import ClasifySkins

/// #1248 (Jason on build 176, the 17 Pro Max on its side: "the drag isn't smooth as the main",
/// "it doesn't follow your finger"). A finger that starts on the middle cover and drags at a
/// known speed, frame by frame at 120 Hz, through the skin's finger code, the reducer and the
/// strip's pose, on BOTH screens: the front Cover Flow (`FlowFinger`, `CoverFlowStrip.pose`)
/// and the album screen (`InnerStripFinger`, `InnerStripPhysics`, `InnerStripPose`). Each frame
/// logs the finger's travel, the travel of the cover that was under it, and the gap between
/// them, in the screen's own units (front: screen units; album: design points, 1 window point
/// on the Pro Max). The cover under the finger must stay under it, as on the front.
/// It measures where the strip is drawn for each finger place; it cannot measure frame times.
@MainActor @Suite struct InnerFingerFollowTests {
    /// The finger's speed in the screen's own units a second, and the frames (120 Hz, 0.5 s).
    static let speed = 600.0, frames = 60, rate = 120.0
    /// The most the cover under the finger may be off it, in the screen's units.
    static let allowed = 2.0

    /// Twenty albums, one song each, Apple Music on the phone.
    static func library() -> AppState {
        var s = sampleState(platform: .phone)
        s.service = .appleMusic; s.words = .appleMusic
        let tracks = (0..<20).map { i in
            Track(id: "t\(i)", title: "Song \(i)", artist: "Artist", duration: 200, coverID: "c\(i)",
                  album: Album(id: "applemusic:album:\(i)", name: "Album " + (i < 10 ? "0" : "") + "\(i)", artist: "Artist"))
        }
        s.library.removeAll { $0.id.hasPrefix("spotify:playlist:") }
        s.library[0].tracks = tracks
        s.library.append(Playlist(id: Playlist.libraryID, name: "", tracks: tracks))
        s.loadedTracks = [Playlist.likedSongsID, Playlist.libraryID]
        s.playlistsLoaded = true
        return s
    }

    static func send(_ s: inout AppState, _ action: Action, at now: Double) {
        reduce(&s, action, Dependencies(now: { now }, random: { _ in 0 }))
    }

    /// One frame: the finger's travel, the cover's travel, and the gap (cover - finger).
    struct Step { let finger: Double, cover: Double; var gap: Double { cover - finger } }

    /// The front Cover Flow: `FlowFinger` sends translation / `flowFirst`; the strip draws
    /// `CoverFlowStrip.pose(index - pos)`. The finger moves left, the strip toward the last album.
    static func front() throws -> [Step] {
        var s = library()
        var flow = Frame(screen: .coverFlow)
        flow.sel = 2
        s.stack = [Frame(screen: .main), flow]
        let m = PocketMeasures.phone, start = 100.0
        #expect(s.top.screen == .coverFlow && s.features.coverFlowSwipe)
        func coverX(_ now: Double) -> Double {
            let pos = s.flowShownPos(at: now) ?? Double(s.top.sel)
            return CoverFlowStrip.pose(2 - pos, measures: m).x
        }
        let x0 = coverX(start)
        return (0...frames).map { k in
            let now = start + Double(k) / rate, dx = -speed * Double(k) / rate
            send(&s, .flowDrag(travel: dx / m.flowFirst), at: now)
            return Step(finger: dx, cover: coverX(now) - x0)
        }
    }

    /// The album screen on the 17 Pro Max on its side (956 x 440): `InnerAlbumScreen.pageSwipe`
    /// sends `InnerStripFinger.move` of translation / scale; the strip draws `InnerStripPose`.
    static func album() throws -> [Step] {
        var s = library()
        s.setupDone = true; s.signedIn = true  // `sidewaysAllowed`
        s.stack = [Frame(screen: .main)]
        send(&s, .screenShape(.wide), at: 99)
        #expect(s.innerLook == .albums)
        let layout = InnerLayout(width: 956, height: 440), m = layout.measures, k = layout.scale
        let start = 100.0, index = s.innerIndex
        func coverX(_ now: Double) -> Double {
            InnerStripPose.cover(index, place: s.innerPlace(at: now), in: m)?.x ?? .nan
        }
        let x0 = coverX(start)
        var finger = try #require(InnerStripFinger(at: CGPoint(x: m.center, y: m.top + m.side / 2), in: m,
                                                   place: s.innerPlace(at: start), count: s.coverFlowAlbums.count, layout: layout))
        return (0...frames).map { f in
            let now = start + Double(f) / rate, dx = -speed * Double(f) / rate
            send(&s, .flowDrag(travel: finger.move(dx: dx / k, dy: 0)), at: now)
            return Step(finger: dx / k, cover: coverX(now) - x0)
        }
    }

    static func table(_ name: String, _ frames: [Step]) -> String {
        let rows = frames.enumerated().filter { $0.offset % 6 == 0 || $0.offset < 4 }.map { i, f in
            String(format: "  frame %2d (%3.0f ms): finger %7.1f, cover %7.1f, gap %+6.1f", i, Double(i) / rate * 1000, f.finger, f.cover, f.gap)
        }
        let worst = frames.map { abs($0.gap) }.max() ?? 0
        return "#1248 \(name): worst gap \(String(format: "%.1f", worst))\n" + rows.joined(separator: "\n")
    }

    @Test func theFrontsCoverStaysUnderTheFinger() throws {
        let frames = try Self.front()
        print(Self.table("front Cover Flow", frames))
        // Within the first cover step (the strip's straight part): the cover is under the finger.
        let near = frames.filter { abs($0.finger) <= PocketMeasures.phone.flowFirst }
        #expect(near.count > 10)
        for f in near { #expect(abs(f.gap) <= Self.allowed, "front: finger \(f.finger), cover \(f.cover)") }
    }

    @Test func theAlbumScreensCoverStaysUnderTheFingerAsOnTheFront() throws {
        let frames = try Self.album()
        print(Self.table("album screen (17 Pro Max on its side)", frames))
        let near = frames.filter { abs($0.finger) <= InnerMeasures.side.first }
        #expect(near.count > 10)
        for f in near { #expect(abs(f.gap) <= Self.allowed, "album: finger \(f.finger), cover \(f.cover)") }
    }
}
