import Testing
@testable import ClasifyCore

/// Smooth moves C2 (Jason's OK 19:38 JST 12-19): while the display link runs (a move, a hold,
/// a glide), cover arrivals redraw the skins once per frame, not once per cover. The rule
/// (CTO): a cover on screen never shows without its picture because of the grouping. The
/// picture is in memory before its arrival counts, so the only way to break the rule is an
/// arrival whose redraw never comes, or comes late. These tests show that every arrival gets
/// its redraw at the next frame, at the link's end, or at `maxWait` at the latest.
@Suite struct ArrivalBatchTests {
    /// No link: each arrival redraws at once, as before.
    @Test func withNoFramesEachArrivalRedrawsAtOnce() {
        var b = ArrivalBatch()
        #expect(b.landed(at: 0, framed: false))
        #expect(b.landed(at: 0.001, framed: false))
        #expect(!b.frame())  // nothing waits
    }

    /// Three arrivals in one frame: one redraw, at the frame.
    @Test func arrivalsInOneFrameRedrawOnceAtTheFrame() {
        var b = ArrivalBatch()
        var redraws = 0
        for t in [0.001, 0.003, 0.006] where b.landed(at: t, framed: true) { redraws += 1 }
        #expect(redraws == 0 && b.waiting)
        if b.frame() { redraws += 1 }
        #expect(redraws == 1 && !b.waiting)
        #expect(!b.frame())  // a frame with no arrival: no redraw
        // An arrival after the frame waits for the next one.
        #expect(!b.landed(at: 0.010, framed: true))
        #expect(b.frame() && !b.waiting)
    }

    /// The hard rule over a run: no arrival is left without its redraw. After every frame
    /// nothing waits, and every arrival is counted in the redraw that follows it.
    @Test func noArrivalIsLeftWithoutItsRedraw() {
        var b = ArrivalBatch()
        var waitingSince: Double?
        var longest = 0.0
        var t = 0.0
        for step in 0..<1_000 {
            t += 0.001
            if step % 3 == 0 {
                if b.landed(at: t, framed: true) { waitingSince = nil } else if waitingSince == nil { waitingSince = t }
            }
            if step % 8 == 7 {  // a 120 Hz frame every ~8 ms
                if b.frame(), let since = waitingSince { longest = max(longest, t - since) }
                waitingSince = nil
                #expect(!b.waiting)
            }
        }
        #expect(longest <= 0.0085)  // at most one frame
    }

    /// The link stops, or a frame does not come: the arrivals wait at most `maxWait`.
    @Test func aLateFrameNeverHoldsAnArrivalPastTheMaxWait() {
        var b = ArrivalBatch()
        #expect(!b.landed(at: 1.000, framed: true))
        #expect(!b.overdue(at: 1.000 + ArrivalBatch.maxWait - 0.001))
        #expect(b.overdue(at: 1.000 + ArrivalBatch.maxWait))
        #expect(b.frame())  // the loader's own timer redraws
        #expect(!b.overdue(at: 9))  // nothing waits: nothing overdue
        #expect(ArrivalBatch.maxWait <= 0.034)  // two 60 Hz frames
    }

    /// The link stopped with an arrival waiting, and the next arrival comes with no link: it
    /// redraws at once, and the waiting one with it.
    @Test func anArrivalWithNoFramesAlsoRedrawsTheWaitingOnes() {
        var b = ArrivalBatch()
        #expect(!b.landed(at: 0, framed: true))
        #expect(b.landed(at: 0.002, framed: false))
        #expect(!b.waiting && !b.frame())
    }
}
