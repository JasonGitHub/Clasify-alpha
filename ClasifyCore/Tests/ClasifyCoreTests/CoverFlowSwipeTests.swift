import Foundation
import Testing
@testable import ClasifyCore

/// CLA-306: the finger swipe's math on the iPhone's Cover Flow strip (the mock's numbers).
struct CoverFlowSwipeTests {
    @Test func theStripFollowsTheFingerAndStopsAtTheEnds() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStripFollowsTheFingerAndStopsAtTheEnds") }

        #expect(CoverFlowSwipe.pos(start: 5, travel: 1.5, count: 20) == 3.5)  // a finger to the right
        #expect(CoverFlowSwipe.pos(start: 5, travel: -2.25, count: 20) == 7.25)
        #expect(CoverFlowSwipe.pos(start: 1, travel: 4, count: 20) == 0)  // the first cover stops it
        #expect(CoverFlowSwipe.pos(start: 18, travel: -4, count: 20) == 19)  // and the last
        #expect(CoverFlowSwipe.pos(start: 0, travel: -3, count: 1) == 0)
    }

    @Test func aSlowLiftSnapsToTheNearestCoverAWhileAhead() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSlowLiftSnapsToTheNearestCoverAWhileAhead") }

        #expect(CoverFlowSwipe.release(pos: 3.4, velocity: 0, count: 20) == .snap(3))
        #expect(CoverFlowSwipe.release(pos: 3.4, velocity: 1.5, count: 20) == .snap(4))  // 3.4 + 0.18
        #expect(CoverFlowSwipe.release(pos: 3.6, velocity: -2.1, count: 20) == .snap(3))  // 3.6 - 0.252
        #expect(CoverFlowSwipe.release(pos: 0.2, velocity: -2, count: 20) == .snap(0))
    }

    @Test func aFlickCoastsAndSlowsBy004PerSecond() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFlickCoastsAndSlowsBy004PerSecond") }

        guard case .coast(let coast) = CoverFlowSwipe.release(pos: 2, velocity: 10, count: 100) else {
            Issue.record("a flick coasts"); return
        }
        // The speed falls to 2.2 at t = ln(2.2/10) / ln(0.04).
        let end = log(2.2 / 10) / log(0.04)
        #expect(abs(coast.glideEnd - end) < 1e-9)
        let to = 2 + 10 * (pow(0.04, end) - 1) / log(0.04)
        #expect(abs(coast.glideTo - to) < 1e-9)
        #expect(coast.target == Int((to + 2.2 * 0.12).rounded()))
        #expect(abs(coast.duration - (end + CoverFlowSwipe.settle)) < 1e-9)
        // It only moves on, slower each frame, and lands on its cover.
        var last = coast.pos(at: 0), lastStep = Double.infinity
        for frame in 1...Int(coast.glideEnd * 60) {
            let p = coast.pos(at: Double(frame) / 60)
            #expect(p > last && p - last < lastStep)
            lastStep = p - last
            last = p
        }
        #expect(coast.pos(at: coast.duration) == Double(coast.target))
        #expect(coast.pos(at: coast.duration + 1) == Double(coast.target))
    }

    @Test func aFlickStopsAtTheEnd() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFlickStopsAtTheEnd") }

        guard case .coast(let coast) = CoverFlowSwipe.release(pos: 5, velocity: -30, count: 50) else {
            Issue.record("a flick coasts"); return
        }
        #expect(coast.target == 0 && coast.glideTo == 0)
        #expect(coast.duration == coast.glideEnd)  // no ease: it stops at the first cover
        #expect(abs(coast.pos(at: coast.glideEnd) - 0) < 1e-9)
        // A flick toward the end where it already is moves nothing.
        #expect(CoverFlowSwipe.release(pos: 49, velocity: 20, count: 50) == .snap(49))
    }

    @Test func eachCoverThatPassesTheMiddleHasOneCrossingInOrder() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) eachCoverThatPassesTheMiddleHasOneCrossingInOrder") }

        guard case .coast(let coast) = CoverFlowSwipe.release(pos: 2.3, velocity: 12, count: 100) else {
            Issue.record("a flick coasts"); return
        }
        let crossings = coast.crossings
        #expect(crossings.map(\.cover) == Array(3...coast.target))
        #expect(zip(crossings, crossings.dropFirst()).allSatisfy { $0.time < $1.time })
        #expect(crossings.allSatisfy { $0.time >= 0 && $0.time <= coast.duration })
        // At each crossing the strip is half way between the two covers.
        for c in crossings {
            #expect(abs(coast.pos(at: c.time) - (Double(c.cover) - 0.5)) < 0.01)
        }
    }

    @Test func aCoastBackwardCountsDown() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aCoastBackwardCountsDown") }

        guard case .coast(let coast) = CoverFlowSwipe.release(pos: 40, velocity: -8, count: 100) else {
            Issue.record("a flick coasts"); return
        }
        #expect(coast.crossings.map(\.cover) == Array((coast.target...39).reversed()))
    }

    /// CTO on #878: a flick from between two covers, past the far side of its start cover.
    @Test func aFlickFromBetweenTwoCoversCrossesInOrder() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFlickFromBetweenTwoCoversCrossesInOrder") }

        for v in [-7.0, 7.0, -15.0, 15.0] {
            guard case .coast(let coast) = CoverFlowSwipe.release(pos: 3.4, velocity: v, count: 40) else {
                Issue.record("a flick coasts"); return
            }
            let crossings = coast.crossings
            let way = v > 0 ? 1 : -1
            #expect(crossings.first?.cover == 3 + way)
            #expect(crossings.map(\.cover) == Array(stride(from: 3 + way, through: coast.target, by: way)))
            #expect(zip(crossings, crossings.dropFirst()).allSatisfy { $0.time <= $1.time })
            for c in crossings {
                #expect(abs(coast.pos(at: c.time) - (Double(c.cover) - 0.5 * Double(way))) < 0.01)
            }
        }
    }
}
