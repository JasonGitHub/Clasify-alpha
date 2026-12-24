import Foundation
import Testing
@testable import ClasifyCore

/// #1248 (Jason on build 176: the album strip "doesn't follow your finger"). The Linux half of
/// `InnerFingerFollowTests` (ClasifySkins): the album screen of the 17 Pro Max on its side,
/// with the finger's travel as `InnerStripFinger.move` turns it into covers
/// (`InnerStripPhysics.travel`; before #1248 it was nothing under 8 points, then points /
/// `pointsPerCover`, red in run 51338103782). A finger on the middle cover
/// drags left at 600 points a second, frame by frame at 120 Hz, through the reducer and
/// `InnerStripPose`. Per frame: the finger's travel, the travel of the cover that was under
/// it, and the gap. On the front Cover Flow the cover stays under the finger for the first
/// cover step (`InnerFingerFollowTests`), so the album screen must too.
@Suite struct InnerFingerFollowCoreTests {
    static let speed = 600.0, frames = 60, rate = 120.0, allowed = 2.0
    struct Step { let finger: Double, cover: Double; var gap: Double { cover - finger } }

    static func steps() -> [Step] {
        var s = InnerAlbumsTests.wide((0..<20).map { "Album " + ($0 < 10 ? "0" : "") + "\($0)" })
        #expect(s.innerLook == .albums)
        let m = InnerLayout(width: 956, height: 440).measures
        let start = 100.0, index = s.innerIndex
        func coverX(_ now: Double) -> Double { InnerStripPose.cover(index, place: s.innerPlace(at: now), in: m)?.x ?? .nan }
        let x0 = coverX(start)
        return (0...frames).map { f in
            let now = start + Double(f) / rate, dx = -speed * Double(f) / rate
            let travel = InnerStripPhysics.travel(forFinger: dx, start: Double(index), under: index, in: m)
            reduce(&s, .flowDrag(travel: travel), Dependencies(now: { now }, random: { _ in 0 }))
            return Step(finger: dx, cover: coverX(now) - x0)
        }
    }

    @Test func theAlbumScreensCoverStaysUnderTheFinger() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theAlbumScreensCoverStaysUnderTheFinger") }

        let steps = Self.steps()
        let rows = steps.enumerated().filter { $0.offset % 3 == 0 }.map { i, f in
            String(format: "  frame %2d (%3.0f ms): finger %7.1f, cover %7.1f, gap %+6.1f", i, Double(i) / Self.rate * 1000,
                   f.finger, f.cover, f.gap)
        }
        print("#1248 album screen (Linux): worst gap \(steps.map { abs($0.gap) }.max() ?? 0)\n" + rows.joined(separator: "\n"))
        let near = steps.filter { abs($0.finger) <= InnerMeasures.side.first }
        #expect(near.count > 10)
        let off = near.filter { abs($0.gap) > Self.allowed }
        #expect(off.isEmpty, "\(off.count) of \(near.count) frames off the finger by more than \(Self.allowed) points, worst \(near.map { abs($0.gap) }.max() ?? 0)")
    }
}
