import Testing
@testable import ClasifyCore

/// #1248: the finger's travel on the album strip (`InnerStripPhysics.travel`, `.velocity`): the
/// cover under the finger moves with it, the lift's glide goes on at the finger's speed, the
/// ends still give, a touch that does not move leaves the strip where it was, and the #1240
/// ticks still come once per album that reaches the middle.
@Suite @MainActor struct InnerFingerTravelTests {
    let m = InnerMeasures.side

    @Test func theCoverUnderTheFingerMovesWithIt() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCoverUnderTheFingerMovesWithIt") }

        for (start, under) in [(4.0, 4), (4.0, 5), (4.0, 3), (3.6, 4)] {
            for dx in stride(from: -400.0, through: 400, by: 25) {
                let t = InnerStripPhysics.travel(forFinger: dx, start: start, under: under, in: m)
                let d0 = Double(under) - start
                let moved = InnerStripPhysics.fingerX(d0 + t, in: m) - InnerStripPhysics.fingerX(d0, in: m)
                #expect(abs(moved - dx) < 0.01, "start \(start) under \(under) dx \(dx): \(moved)")
                // Within the first side place it is the cover's drawn place.
                if abs(d0 + t) <= 1 {
                    let pose = InnerStripPose.cover(under, place: start - t, in: m)?.x ?? .nan
                    let pose0 = InnerStripPose.cover(under, place: start, in: m)?.x ?? .nan
                    if abs(d0) <= 1 { #expect(abs(pose - pose0 - dx) < 0.01, "drawn: start \(start) dx \(dx)") }
                }
            }
        }
        #expect(InnerStripPhysics.travel(forFinger: 0, start: 4, under: 4, in: m) == 0)
        #expect(InnerStripPhysics.travel(forFinger: -m.first, start: 4, under: 4, in: m) == -1)
        // Past the first place, one place per `first` points, as the front's one cover per `flowFirst`.
        #expect(abs(InnerStripPhysics.travel(forFinger: -3 * m.first, start: 4, under: 4, in: m) + 3) < 1e-9)
    }

    @Test func theLiftsGlideStartsAtTheFingersSpeedWithNoJump() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLiftsGlideStartsAtTheFingersSpeedWithNoJump") }

        let s = InnerAlbumsTests.wide()
        let index = s.innerIndex, start = Double(index)
        for dx in [-40.0, -100, -150, -250] {
            var t = s
            let travel = InnerStripPhysics.travel(forFinger: dx, start: start, under: index, in: m)
            send(&t, .flowDrag(travel: travel), now: 100)
            let place = t.innerPlace(at: 100)
            let speed = -600.0  // points a second, to the left
            let v = InnerStripPhysics.velocity(forFinger: speed, start: start, under: index, travel: travel, in: m)
            send(&t, .flowLift(velocity: v), now: 100)
            #expect(abs(t.innerPlace(at: 100) - place) < 1e-9, "dx \(dx): no jump at the lift")
            // The cover under the finger, 1 ms on: it moved at the finger's speed.
            let h = 0.001
            let x0 = InnerStripPhysics.fingerX(Double(index) - t.innerPlace(at: 100), in: m)
            let x1 = InnerStripPhysics.fingerX(Double(index) - t.innerPlace(at: 100 + h), in: m)
            #expect(abs((x1 - x0) / h - speed) < 600 * 0.05, "dx \(dx): \((x1 - x0) / h) pt/s")
        }
    }

    @Test func theStripStillGivesPastTheEnds() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStripStillGivesPastTheEnds") }

        var s = InnerAlbumsTests.wide()
        #expect(s.innerIndex == 0)
        // A finger on the first album moves right 300 points: past the start, the strip gives.
        let travel = InnerStripPhysics.travel(forFinger: 300, start: 0, under: 0, in: m)
        send(&s, .flowDrag(travel: travel), now: 100)
        #expect(abs(s.innerPlace(at: 100) - (-travel * InnerStripPhysics.give)) < 1e-9)
        #expect(s.innerPlace(at: 100) < 0 && s.innerPlace(at: 100) > -travel)
        send(&s, .flowLift(velocity: 0), now: 100)
        #expect(s.inner.glide?.target == 0)
    }

    /// Codex on #1250: a finger that catches the strip while it springs back from past an end
    /// holds it where it shows; the end's give is not applied a second time.
    @Test func aFingerThatCatchesTheBounceHoldsTheStripWhereItShows() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFingerThatCatchesTheBounceHoldsTheStripWhereItShows") }

        for (start, finger) in [(0.0, 300.0), (9.0, -300.0)] {
            var s = InnerAlbumsTests.wide()
            if start > 0 { send(&s, .flowTap(index: Int(start)), now: 0) }
            let under = Int(start)
            let travel = InnerStripPhysics.travel(forFinger: finger, start: start, under: under, in: m)
            send(&s, .flowDrag(travel: travel), .flowLift(velocity: 0), now: 100)
            let shown = s.innerPlace(at: 100.02)  // springing back, still past the end
            #expect(shown < 0 || shown > Double(s.coverFlowAlbums.count - 1))
            send(&s, .flowDrag(travel: 0), now: 100.02)
            #expect(abs(s.innerPlace(at: 100.02) - shown) < 1e-9, "caught at \(shown): \(s.innerPlace(at: 100.02))")
            // A small move from there moves it by the give, not more.
            send(&s, .flowDrag(travel: 0.1 * (finger < 0 ? 1 : -1)), now: 100.03)
            #expect(abs(abs(s.innerPlace(at: 100.03) - shown) - 0.1 * InnerStripPhysics.give) < 1e-9)
        }
    }

    /// Codex on #1250 (bb32ab3): under Reduce Motion the screen shows the middle album while the
    /// store's glide still runs. The finger's travel carries the gap (`InnerStripFinger.hidden`),
    /// so the strip stays where it shows and moves from there.
    @Test func underReduceMotionTheFingerHoldsTheMiddleAlbumShown() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) underReduceMotionTheFingerHoldsTheMiddleAlbumShown") }

        var s = InnerAlbumsTests.wide()
        send(&s, .flowTap(index: 4), now: 100)  // a glide to album 4 starts
        let storePlace = InnerStripPhysics.unGiven(s.innerPlace(at: 100.1), count: s.coverFlowAlbums.count)
        #expect(abs(storePlace - 4) > 0.01)  // still on its way
        let hidden = storePlace - 4
        send(&s, .flowDrag(travel: hidden), now: 100.1)
        #expect(abs(s.innerPlace(at: 100.1) - 4) < 1e-9)
        let travel = InnerStripPhysics.travel(forFinger: -30, start: 4, under: 4, in: m)
        send(&s, .flowDrag(travel: travel + hidden), now: 100.2)
        #expect(abs(s.innerPlace(at: 100.2) - (4 - travel)) < 1e-9)
        // A still tap beside the covers: back to 4, no glide.
        send(&s, .flowDrag(travel: hidden), .flowLift(velocity: 0), now: 100.3)
        #expect(s.inner.drag == nil && s.inner.glide == nil && s.innerPlace(at: 101) == 4)
    }

    @Test func aTouchThatDoesNotMoveLeavesTheStripWhereItWas() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aTouchThatDoesNotMoveLeavesTheStripWhereItWas") }

        var s = InnerAlbumsTests.wide()
        send(&s, .flowTap(index: 4), now: 0)  // album 4 in the middle, at rest by 100 s
        #expect(abs(s.innerPlace(at: 100) - 4) < 1e-6)
        let small = InnerStripPhysics.travel(forFinger: -5, start: 4, under: 4, in: m)
        // A tap beside the covers that moved 5 points: the finger's lift (`InnerStripFinger.lift`).
        var beside = s
        send(&beside, .flowDrag(travel: small), now: 100)
        #expect(beside.innerPlace(at: 100) != 4)
        send(&beside, .flowDrag(travel: 0), .flowLift(velocity: 0), now: 100.1)
        #expect(beside.inner.drag == nil && beside.inner.glide == nil && beside.innerPlace(at: 101) == 4)
        #expect(beside.inner.middle == s.inner.middle)
        // A tap on the middle cover that moved 5 points: it opens, from exactly its place.
        var middle = s
        send(&middle, .flowDrag(travel: small), .flowDrag(travel: 0), .flowTap(index: 4), now: 100)
        #expect(middle.inner.open && middle.inner.glide == nil && middle.innerPlace(at: 101) == 4)
    }

    @Test func aDragStillTicksOncePerAlbumThatReachesTheMiddle() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aDragStillTicksOncePerAlbumThatReachesTheMiddle") }

        let p = InnerFlowSoundTests.Phone()  // album 4 in the middle
        let travels = stride(from: 0.0, through: -380, by: -20).map {
            InnerStripPhysics.travel(forFinger: $0, start: 4, under: 4, in: m)
        }
        p.fingers(travels.map { Action.flowDrag(travel: $0) })
        // 380 points left: the strip moved past 2.16 places, so albums 5 and 6 reached the middle.
        #expect(p.store.state.innerIndex == 6)
        #expect(p.ticks.count == 2)
    }
}
