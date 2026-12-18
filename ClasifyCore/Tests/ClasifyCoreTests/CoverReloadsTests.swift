import Testing
@testable import ClasifyCore

/// CTO 12-18 (log only): the same covers load again and again at the first run's exit (build 130:
/// disk loads 11 -> 1430 in 7 s). The line counts, per second, the loads, the covers loaded more
/// than once, and the loads of a cover that arrived less than 1 s before. No names, no IDs.
@Test func coverReloadsCountTheRepeatsOfOneSecond() {
    var r = CoverReloads()
    #expect(r.started("a", now: 10, arrivedAt: nil, wanted: false) == nil)
    #expect(r.started("a", now: 10.2, arrivedAt: 10.1, wanted: false) == nil)
    #expect(r.started("a", now: 10.4, arrivedAt: 10.3, wanted: true) == nil)
    #expect(r.started("b", now: 10.5, arrivedAt: 2, wanted: false) == nil)
    #expect(r.tick(now: 10.9) == nil)
    #expect(r.tick(now: 11.0) == "cover reloads: 4 loads in 1000 ms, 1 cover loaded more than once (most 3 times), "
        + "1 loaded again within 1 s of arriving, 1 of them wanted")
    #expect(r.tick(now: 12.5) == nil)  // nothing since: no line
    // A second with no repeat writes nothing; the next load starts a new second.
    #expect(r.started("c", now: 20, arrivedAt: nil, wanted: false) == nil)
    #expect(r.started("d", now: 21.2, arrivedAt: nil, wanted: false) == nil)
    #expect(r.tick(now: 22.3) == nil)
}
