import Foundation
import Testing
@testable import ClasifyCore

/// CLA-308, CLA-364 (log only): the Cover Flow glide frame-time line.
@Suite struct CoverFlowGlideTests {
    /// A glide at 60 Hz with every frame made: no gaps, no tick without a new frame.
    @Test func anEvenGlideAt60Hz() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anEvenGlideAt60Hz") }

        var g = CoverFlowGlide()
        for i in 0..<31 {
            let t = 10 + Double(i) / 60
            g.frame(at: t, covers: 15)
            g.tick(at: t + 0.001, period: 1.0 / 60)
        }
        #expect(g.line() == "cover flow glide: 500 ms moving, 31 frames, 60 fps, longest gap 17 ms, "
            + "gaps over 12 ms: 30, over 25 ms: 0, over 42 ms: 0; display ticks 30 every 17 ms, 0 with no new frame, 0 late, longest 17 ms; "
            + "covers drawn per frame max 15; cover lookups per frame median 0.0 ms, max 0.0 ms; loads landed 0, at most 0 in one frame, in 0 frames; gaps over 25 ms with a landing 0, without 0")
    }

    /// Jason's recording: every other picture repeated (30 new pictures a second on a 60 Hz screen).
    @Test func everyOtherScreenFrameWithNoNewPicture() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) everyOtherScreenFrameWithNoNewPicture") }

        var g = CoverFlowGlide()
        for i in 0..<20 {
            let t = Double(i) / 60
            if i % 2 == 0 { g.frame(at: t, covers: 13) }
            g.tick(at: t + 0.001, period: 1.0 / 60)
        }
        let line = g.line() ?? ""
        #expect(line.hasPrefix("cover flow glide: 300 ms moving, 10 frames, 30 fps, longest gap 33 ms, gaps over 12 ms: 9, over 25 ms: 9, over 42 ms: 0;"))
        // The last tick (after the last frame) is not counted.
        #expect(line.contains("display ticks 18 every 17 ms, 9 with no new frame, 0 late, longest 17 ms"))
    }

    /// Codex on #975: the ticks after a glide's last frame (the strip has stopped, the link runs
    /// on for `pause`) are not counted, also not when the next glide starts.
    @Test func ticksAfterTheLastFrameDoNotCount() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) ticksAfterTheLastFrameDoNotCount") }

        var g = CoverFlowGlide()
        for glide in [0.0, 5.0] {
            for i in 0..<31 {
                let t = glide + Double(i) / 60
                g.frame(at: t, covers: 15)
                g.tick(at: t + 0.001, period: 1.0 / 60)
            }
            for i in 1...6 { g.tick(at: glide + 0.501 + Double(i) / 60, period: 1.0 / 60) }
            g.rest()
        }
        #expect(g.line()?.contains("display ticks 60 every 17 ms, 0 with no new frame, 0 late, longest 17 ms") == true)
    }

    /// A busy main thread: a late tick and a long gap.
    @Test func aBusyMainThreadMakesALateTick() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aBusyMainThreadMakesALateTick") }

        var g = CoverFlowGlide()
        for t in [0.0, 1.0 / 60, 2.0 / 60, 2.0 / 60 + 0.05, 3.0 / 60 + 0.05] {
            g.frame(at: t, covers: 15)
            g.tick(at: t + 0.001, period: 1.0 / 60)
        }
        let line = g.line() ?? ""
        #expect(line.contains("longest gap 50 ms, gaps over 12 ms: 4, over 25 ms: 1, over 42 ms: 1;"))
        #expect(line.contains("display ticks 4 every 17 ms, 0 with no new frame, 1 late, longest 50 ms"))
    }

    /// Codex on #975: a stall over 0.1 s inside a glide stays in it (no rest came between).
    @Test func aLongStallInsideAGlideCounts() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLongStallInsideAGlideCounts") }

        var g = CoverFlowGlide()
        for t in [0.0, 1.0 / 60, 2.0 / 60, 11.0 / 60, 12.0 / 60] {
            g.frame(at: t, covers: 15)
            g.tick(at: t + 0.001, period: 1.0 / 60)
        }
        g.rest()
        let line = g.line() ?? ""
        #expect(line.hasPrefix("cover flow glide: 200 ms moving, 5 frames, 20 fps, longest gap 150 ms, gaps over 12 ms: 4, over 25 ms: 1, over 42 ms: 1;"))
        #expect(line.contains("display ticks 4 every 17 ms, 0 with no new frame, 1 late, longest 150 ms"))
    }

    /// Two glides with a rest and a pause between stay two glides: the pause is no gap, no late tick.
    @Test func twoGlidesWithARestBetweenStayTwo() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) twoGlidesWithARestBetweenStayTwo") }

        var g = CoverFlowGlide()
        for start in [0.0, 0.5] {
            for i in 0..<7 {
                let t = start + Double(i) / 60
                g.frame(at: t, covers: 15)
                g.tick(at: t + 0.001, period: 1.0 / 60)
            }
            g.rest()
        }
        let line = g.line() ?? ""
        #expect(line.hasPrefix("cover flow glide: 200 ms moving, 14 frames, 60 fps, longest gap 17 ms, gaps over 12 ms: 12, over 25 ms: 0, over 42 ms: 0;"))
        #expect(line.contains("display ticks 12 every 17 ms, 0 with no new frame, 0 late, longest 17 ms"))
    }

    /// Lookups and loads count for the frame they come after; two glides add their moving time.
    @Test func lookupsAndLoadsCountPerFrame() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) lookupsAndLoadsCountPerFrame") }

        var g = CoverFlowGlide()
        g.frame(at: 0, covers: 13)
        g.lookedUp(0.002)
        g.loadLanded()
        g.loadLanded()
        g.frame(at: 1.0 / 60, covers: 15)
        g.lookedUp(0.001)
        g.frame(at: 2.0 / 60, covers: 15)
        g.rest()
        // A new glide 1 s later.
        g.frame(at: 1, covers: 15)
        g.loadLanded()
        g.frame(at: 1 + 1.0 / 60, covers: 15)
        let line = g.line() ?? ""
        #expect(line.hasPrefix("cover flow glide: 50 ms moving, 5 frames, 60 fps,"))
        #expect(line.contains("display ticks 0;"))
        #expect(line.hasSuffix("cover lookups per frame median 0.0 ms, max 2.0 ms; loads landed 3, at most 2 in one frame, in 2 frames; gaps over 25 ms with a landing 0, without 0"))
    }

    @Test func noFrameNoLine() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noFrameNoLine") }

        #expect(CoverFlowGlide().line() == nil)
    }

    /// The probe: the display link starts with a glide and stops after it; close gives the line once.
    @MainActor @Test func theProbeStartsAndStopsTheTicks() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theProbeStartsAndStopsTheTicks") }

        let p = CoverFlowGlideProbe()
        var starts = 0
        p.onGlideStart = { starts += 1 }
        p.frame(at: 0, covers: 15)
        p.frame(at: 0.016, covers: 15)
        #expect(starts == 1)
        #expect(p.tick(at: 0.02, period: 1.0 / 60))
        #expect(p.tick(at: 0.5, period: 1.0 / 60))  // a stall: no rest yet, the glide goes on
        p.frame(at: 0.52, covers: 15)
        #expect(starts == 1)
        p.rest()
        #expect(!p.tick(at: 0.54, period: 1.0 / 60))  // rested: the link stops
        p.frame(at: 1, covers: 15)
        #expect(starts == 2)
        #expect(!p.tick(at: 2.5, period: 1.0 / 60))  // no rest seen, no frame for 1 s: stops
        p.loadLanded(at: 3)  // not moving: not counted
        #expect(p.close()?.contains("loads landed 0") == true)
        #expect(p.close() == nil)
    }

    /// The tiny cover measure's line (CLA-308 plan-2).
    @Test func theTinyCoverMeasureLine() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theTinyCoverMeasureLine") }

        let line = TinyCoverMeasure.line(
            items: 600,
            reads: .init(files: 580, seconds: 0.9),
            sizes: [.init(side: 96, made: 580, seconds: 1.84, bytes: 20_900_000), .init(side: 128, made: 580, seconds: 2.1, bytes: 37_100_000)],
            from: .init(small: 570, large: 10, missing: 20, failed: 0))
        #expect(line == "tiny covers: 600 items, on one thread; read 580 files in 900 ms (1.6 ms each); "
            + "96 px: 580 decoded in 1840 ms (3.2 ms each), 20.9 MB; 128 px: 580 decoded in 2100 ms (3.6 ms each), 37.1 MB; "
            + "from small files 570, large files 10, not on disk 20, did not decode 0")
        #expect(TinyCoverMeasure.line(items: 0, reads: .init(files: 0, seconds: 0), sizes: [.init(side: 96, made: 0, seconds: 0, bytes: 0)], from: .init())
            == "tiny covers: 0 items, on one thread; read 0 files in 0 ms (- ms each); 96 px: 0 decoded in 0 ms (- ms each), 0.0 MB; "
            + "from small files 0, large files 0, not on disk 0, did not decode 0")
    }

    /// The small copies wait for the library.
    @Test func theTinyCoverMeasureWaitsForTheLibrary() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theTinyCoverMeasureWaitsForTheLibrary") }

        var s = withCoverFlow(["A album", "B album"])
        #expect(!TinyCoverMeasure.ready(AppState()))
        s.signedIn = true
        s.playlistsLoaded = true
        #expect(TinyCoverMeasure.ready(s) == !s.coverFlowAlbums.isEmpty)
    }

    /// The disk store's file place for a read outside the store (no write).
    @Test func theDiskFilePlace() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theDiskFilePlace") }

        let store = DiskCoverStore(folder: URL(fileURLWithPath: "/tmp/covers"))
        let url = store.fileURL(for: "https://is1-ssl.mzstatic.com/image/thumb/a/300x300bb.jpg")
        #expect(url.deletingLastPathComponent().path == "/tmp/covers")
        #expect(url.lastPathComponent == DiskCoverStore.fileName("https://is1-ssl.mzstatic.com/image/thumb/a/300x300bb.jpg"))
    }

    /// CTO 12-18 (build 122 log): a gap over 25 ms counts apart when a cover load landed in it,
    /// so the log shows whether landings cost frames.
    @Test func slowGapsWithAndWithoutALanding() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) slowGapsWithAndWithoutALanding") }

        var g = CoverFlowGlide()
        g.frame(at: 0, covers: 15)
        g.frame(at: 0.016, covers: 15)  // short gap
        g.loadLanded()
        g.frame(at: 0.050, covers: 15)  // 34 ms, a landing in it
        g.frame(at: 0.084, covers: 15)  // 34 ms, none
        g.loadLanded()
        g.frame(at: 0.100, covers: 15)  // 16 ms, a landing in it
        #expect(g.line()?.hasSuffix("loads landed 2, at most 1 in one frame, in 2 frames; gaps over 25 ms with a landing 1, without 1") == true)
    }

    /// Build 139 log: a 429 ms gap while the display ticks came on time is a strip that did not
    /// move; a gap with a late tick is a busy main thread; a gap with no tick in it says so.
    @Test func slowGapsSplitByWhatTheTicksSaw() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) slowGapsSplitByWhatTheTicksSaw") }

        var g = CoverFlowGlide()
        let period = 1.0 / 120
        func ticks(_ from: Double, _ to: Double) {
            var t = from
            while t <= to + 0.0001 { g.tick(at: t, period: period); t += period }
        }
        g.frame(at: 0, covers: 15)
        g.tick(at: 0.001, period: period)
        g.frame(at: 0.008, covers: 15)
        ticks(0.0093, 0.44)  // on time all through: the strip stood still
        g.frame(at: 0.437, covers: 15)  // 429 ms gap
        g.tick(at: 0.445, period: period)
        g.tick(at: 0.624, period: period)  // 179 ms late: the main thread was busy
        g.frame(at: 0.62, covers: 15)  // 183 ms gap
        g.tick(at: 0.632, period: period)
        g.frame(at: 0.64, covers: 15)  // 20 ms: not slow
        g.frame(at: 0.70, covers: 15)  // 60 ms, no tick after it
        #expect(g.gapsLine() == "cover flow gaps: over 25 ms 3; main thread late 1, longest 183 ms; strip still 1, longest 429 ms; no ticks 1")
        #expect(CoverFlowGlide().gapsLine() == nil)
        // Codex on #1066: the pause between two glides is not a late tick of the next one.
        var two = CoverFlowGlide()
        two.frame(at: 0, covers: 15)
        two.tick(at: 0.001, period: period)
        two.frame(at: 0.008, covers: 15)
        two.tick(at: 0.009, period: period)
        two.rest()
        two.frame(at: 5, covers: 15)  // a new glide
        var t = 5.001
        while t < 5.06 { two.tick(at: t, period: period); t += period }
        two.frame(at: 5.04, covers: 15)  // 40 ms, ticks on time
        #expect(two.gapsLine() == "cover flow gaps: over 25 ms 1; main thread late 0, longest 0 ms; strip still 1, longest 40 ms; no ticks 0")
    }

    /// Flow glide 120: frames placed by the app's clock add what moved the strip and the drawn
    /// steps at the end of the line; with none, the line is as before.
    @Test func clockedFramesAddTheirSourceAndDrawnSteps() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) clockedFramesAddTheirSourceAndDrawnSteps") }

        var g = CoverFlowGlide()
        for i in 0..<10 {
            let t = Double(i) / 120
            g.frame(at: t, covers: 15, source: i < 6 ? .follow : .glide, clocked: true)
            g.tick(at: t + 0.001, period: 1.0 / 120)
            if i == 4 { g.tick(at: t + 0.005, period: 1.0 / 120) }  // a tick with no new frame
        }
        let line = g.line() ?? ""
        #expect(line.hasSuffix("; clock on: drawn steps 9 of ticks 10; source follow 6, finger 0, glide 4"))
        var plain = CoverFlowGlide()
        plain.frame(at: 0, covers: 1, source: .finger)
        plain.frame(at: 0.01, covers: 1, source: .finger, clocked: true)
        #expect(plain.line()?.hasSuffix("; clock 1 of 2 frames: drawn steps 0 of ticks 0; source follow 0, finger 2, glide 0") == true)
        var off = CoverFlowGlide()
        off.frame(at: 0, covers: 1)
        #expect(off.line()?.contains("clock") == false)
    }

    /// 60 Hz fault (build 140): frames that drew the same place as the frame before moved nothing.
    /// Here a new place comes only with a tick (every other frame), as on 140 at 60 Hz.
    @Test func framesAtTheSamePlaceDoNotCountAsMoves() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) framesAtTheSamePlaceDoNotCountAsMoves") }

        var g = CoverFlowGlide()
        for i in 0..<10 {
            let t = Double(i) / 60
            g.frame(at: t, covers: 15, source: .follow, clocked: true, pos: 0.1 * Double(i / 2) + 0.05)
            if i.isMultiple(of: 2) { g.tick(at: t + 0.001, period: 1.0 / 60) }
        }
        // 0.15 s moving: 5 new places = 33 per s; 4 counted ticks (the first starts the count) = 27.
        #expect(g.line()?.hasSuffix("; places 5 of frames 10, moves per s 33, ticks per s 27; way clock") == true)
        var none = CoverFlowGlide()
        none.frame(at: 0, covers: 1)
        #expect(none.line()?.contains("places") == false)
    }
}
