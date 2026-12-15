import Testing
@testable import ClasifyCore

// CLA-350 TEMPORARY diagnostic, not for merge: where the stack goes, frame by frame.
@Suite struct ZZStackDiagTests {
    static let e = Dependencies(now: { 100 }, random: { _ in 0 })

    static func hw(_ name: String, _ body: @escaping () -> Void) {
        let kb = Double(ReducerStackTests.highWater(body)) / 1024
        print("DIAG \(name): \(String(format: "%.1f", kb)) KB")
    }

    static func chain(_ name: String, _ state: AppState, _ action: Action, _ group: @escaping (inout ReducerRun) -> Void) {
        hw("\(name) reduce") { var s = state; reduce(&s, action, e) }
        hw("\(name) run") { var r = ReducerRun(state, action, e); _ = r.run() }
        hw("\(name) apply") { var r = ReducerRun(state, action, e); r.apply() }
        hw("\(name) group") { var r = ReducerRun(state, action, e); group(&r) }
        hw("\(name) empty") { let r = ReducerRun(state, action, e); _ = r.now }
    }

    @Test func diag() { Self.all() }
    static func all() {
        hw("whole script") { ReducerStackTests.script() }
        hw("main rows") {
            let main = mainMenu()
            for row in 0..<main.rows(for: main.top).count { var s = main; send(&s, .wheel(row), .select, .menu) }
        }
        hw("playing buttons") { var s = playing(); send(&s, .play, .next, .prev, .wheel(2), .select, .menu, .select, .tick) }
        hw("holdHome") { var s = playing(); send(&s, .select, .holdHome) }
        hw("shuffle") {
            var s = mainMenu()
            let row = s.rows(for: s.top).firstIndex(of: .shuffleSongs) ?? 0
            send(&s, .wheel(row), .select, .tracksLoaded(token: 1, playlist: Playlist.likedSongsID, tracks: liked.tracks))
        }
        hw("cover flow") { _ = ReducerStackTests.coverFlow() }
        hw("launch") { var s = afterSetup(); send(&s, .launch, .tick, .tick) }
        chain("select main", mainMenu(), .select) { $0.applySelect() }
        chain("menu playing", playing(), .menu) { $0.applyButtons() }
        chain("tick playing", playing(), .tick) { $0.applyPlayback() }
        chain("launch", afterSetup(), .launch) { $0.applySession() }
        hw("nothing") {}
    }
}

@inline(never) func probeFree(_ s: inout AppState) -> Int {
    var n = 0
    n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel
    n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel
    return n
}
@inline(never) func probeFreeStored(_ s: inout AppState) -> Int {
    var n = 0
    n += s.tok; n += s.tok; n += s.tok; n += s.tok; n += s.tok
    n += s.tok; n += s.tok; n += s.tok; n += s.tok; n += s.tok
    return n
}
extension ReducerRun {
    @inline(never) mutating func probeMethod() -> Int {
        var n = 0
        n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel
        n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel
        return n
    }
    @inline(never) mutating func probeMethodStored() -> Int {
        var n = 0
        n += s.tok; n += s.tok; n += s.tok; n += s.tok; n += s.tok
        n += s.tok; n += s.tok; n += s.tok; n += s.tok; n += s.tok
        return n
    }
    @inline(never) mutating func probeMethodWrite() {
        s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1
        s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1
    }
}
@inline(never) func probeFreeWrite(_ s: inout AppState) {
    s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1
    s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1
}

@Suite struct ZZProbeTests {
    @Test func probes() {
        let base = playing()
        ZZStackDiagTests.hw("probe baseline") { var s = base; _ = s.tok; s.tok += 1 }
        ZZStackDiagTests.hw("probe free computed x10") { var s = base; _ = probeFree(&s) }
        ZZStackDiagTests.hw("probe free stored x10") { var s = base; _ = probeFreeStored(&s) }
        ZZStackDiagTests.hw("probe free write x10") { var s = base; probeFreeWrite(&s) }
        ZZStackDiagTests.hw("probe run baseline") { var r = ReducerRun(base, .tick, ZZStackDiagTests.e); r.fx = [] }
        ZZStackDiagTests.hw("probe method computed x10") { var r = ReducerRun(base, .tick, ZZStackDiagTests.e); _ = r.probeMethod() }
        ZZStackDiagTests.hw("probe method stored x10") { var r = ReducerRun(base, .tick, ZZStackDiagTests.e); _ = r.probeMethodStored() }
        ZZStackDiagTests.hw("probe method write x10") { var r = ReducerRun(base, .tick, ZZStackDiagTests.e); r.probeMethodWrite() }
    }
}


struct ProbeBig {
    var f0: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f1: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f2: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f3: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f4: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f5: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f6: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f7: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f8: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f9: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f10: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f11: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f12: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f13: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f14: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f15: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f16: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f17: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f18: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f19: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f20: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f21: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f22: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f23: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f24: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f25: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f26: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f27: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f28: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f29: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f30: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f31: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var arr: [Int] = [1]
    var x = 1
    var c: Int { x + arr.count }
}
struct ProbeBigAddr {
    var f0: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f1: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f2: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f3: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f4: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f5: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f6: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f7: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f8: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f9: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f10: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f11: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f12: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f13: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f14: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f15: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f16: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f17: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f18: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f19: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f20: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f21: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f22: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f23: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f24: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f25: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f26: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f27: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f28: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f29: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f30: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f31: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var arr: [Int] = [1]
    var x = 1
    var opaque: any Sendable = 0
    var c: Int { x + arr.count }
}
@inline(never) func probeBig(_ s: inout ProbeBig) -> Int {
    var n = 0
    n += s.c; n += s.c; n += s.c; n += s.c; n += s.c; n += s.c; n += s.c; n += s.c; n += s.c; n += s.c
    return n
}
@inline(never) func probeBigAddr(_ s: inout ProbeBigAddr) -> Int {
    var n = 0
    n += s.c; n += s.c; n += s.c; n += s.c; n += s.c; n += s.c; n += s.c; n += s.c; n += s.c; n += s.c
    return n
}
@Suite struct ZZProbeAddrTests {
    @Test func probes() {
        ZZStackDiagTests.hw("probe big loadable x10") { var s = ProbeBig(); _ = probeBig(&s) }
        ZZStackDiagTests.hw("probe big address-only x10") { var s = ProbeBigAddr(); _ = probeBigAddr(&s) }
        print("DIAG probe sizes \(MemoryLayout<ProbeBig>.size) \(MemoryLayout<ProbeBigAddr>.size)")
    }
}

func probeSize<T>(_ x: T) -> Int { MemoryLayout<T>.size }
func probeName<T>(_ x: T) -> String { String(describing: T.self) }
@Suite struct ZZFieldSizes {
    @Test func sizes() {
        let s = playing()
        var rows: [(String, Int, String)] = []
        for c in Mirror(reflecting: s).children { rows.append((c.label ?? "?", probeSize(c.value), probeName(c.value))) }
        print("DIAG fields \(rows.count), sum \(rows.map(\.1).reduce(0, +))")
        for r in rows.sorted(by: { $0.1 > $1.1 }).prefix(40) { print("DIAG field \(r.1) \(r.0): \(r.2)") }
        let small = rows.filter { $0.1 <= 9 }.count, mid = rows.filter { $0.1 > 9 && $0.1 <= 17 }.count
        print("DIAG fields <=9 B: \(small), 10-17 B: \(mid), >17 B: \(rows.count - small - mid)")
    }
}

struct PGetSet {
    var f0: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f1: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f2: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f3: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f4: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f5: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f6: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f7: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f8: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f9: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f10: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f11: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f12: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f13: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f14: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f15: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f16: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f17: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f18: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f19: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f20: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f21: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f22: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f23: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f24: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f25: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f26: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f27: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f28: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f29: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f30: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f31: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f32: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f33: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f34: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f35: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f36: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f37: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f38: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f39: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var stack: [Frame] = [Frame(screen: .main)]
    var top: Frame {
        get { stack[stack.count - 1] }
        set { stack[stack.count - 1] = newValue }
    }
}
@inline(never) func readPGetSet(_ s: inout PGetSet) -> Int {
    var n = 0
    n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel
    n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel
    return n
}
@inline(never) func writePGetSet(_ s: inout PGetSet) {
    s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1
    s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1
}
struct PAlways {
    var f0: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f1: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f2: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f3: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f4: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f5: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f6: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f7: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f8: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f9: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f10: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f11: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f12: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f13: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f14: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f15: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f16: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f17: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f18: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f19: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f20: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f21: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f22: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f23: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f24: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f25: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f26: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f27: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f28: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f29: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f30: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f31: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f32: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f33: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f34: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f35: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f36: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f37: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f38: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f39: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var stack: [Frame] = [Frame(screen: .main)]
    var top: Frame {
        @inline(__always) get { stack[stack.count - 1] }
        @inline(__always) set { stack[stack.count - 1] = newValue }
    }
}
@inline(never) func readPAlways(_ s: inout PAlways) -> Int {
    var n = 0
    n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel
    n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel
    return n
}
@inline(never) func writePAlways(_ s: inout PAlways) {
    s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1
    s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1
}
struct PTransparent {
    var f0: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f1: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f2: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f3: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f4: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f5: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f6: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f7: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f8: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f9: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f10: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f11: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f12: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f13: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f14: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f15: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f16: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f17: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f18: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f19: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f20: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f21: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f22: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f23: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f24: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f25: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f26: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f27: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f28: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f29: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f30: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f31: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f32: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f33: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f34: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f35: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f36: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f37: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f38: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f39: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var stack: [Frame] = [Frame(screen: .main)]
    var top: Frame {
        @_transparent get { stack[stack.count - 1] }
        @_transparent set { stack[stack.count - 1] = newValue }
    }
}
@inline(never) func readPTransparent(_ s: inout PTransparent) -> Int {
    var n = 0
    n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel
    n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel
    return n
}
@inline(never) func writePTransparent(_ s: inout PTransparent) {
    s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1
    s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1
}
struct PReadModify {
    var f0: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f1: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f2: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f3: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f4: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f5: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f6: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f7: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f8: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f9: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f10: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f11: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f12: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f13: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f14: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f15: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f16: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f17: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f18: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f19: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f20: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f21: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f22: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f23: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f24: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f25: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f26: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f27: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f28: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f29: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f30: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f31: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f32: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f33: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f34: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f35: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f36: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f37: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f38: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var f39: (Int, Int, Int, Int, Int, Int, Int, Int) = (0, 0, 0, 0, 0, 0, 0, 0)
    var stack: [Frame] = [Frame(screen: .main)]
    var top: Frame {
        _read { yield stack[stack.count - 1] }
        _modify { yield &stack[stack.count - 1] }
    }
}
@inline(never) func readPReadModify(_ s: inout PReadModify) -> Int {
    var n = 0
    n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel
    n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel; n += s.top.sel
    return n
}
@inline(never) func writePReadModify(_ s: inout PReadModify) {
    s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1
    s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1; s.top.sel += 1
}

@inline(never) func readStoredPath(_ s: inout AppState) -> Int {
    var n = 0
    n += s.stack[s.stack.count - 1].sel; n += s.stack[s.stack.count - 1].sel; n += s.stack[s.stack.count - 1].sel
    n += s.stack[s.stack.count - 1].sel; n += s.stack[s.stack.count - 1].sel; n += s.stack[s.stack.count - 1].sel
    n += s.stack[s.stack.count - 1].sel; n += s.stack[s.stack.count - 1].sel; n += s.stack[s.stack.count - 1].sel
    n += s.stack[s.stack.count - 1].sel
    return n
}
@inline(never) func writeStoredPath(_ s: inout AppState) {
    s.stack[s.stack.count - 1].sel += 1; s.stack[s.stack.count - 1].sel += 1; s.stack[s.stack.count - 1].sel += 1
    s.stack[s.stack.count - 1].sel += 1; s.stack[s.stack.count - 1].sel += 1; s.stack[s.stack.count - 1].sel += 1
    s.stack[s.stack.count - 1].sel += 1; s.stack[s.stack.count - 1].sel += 1; s.stack[s.stack.count - 1].sel += 1
    s.stack[s.stack.count - 1].sel += 1
}
@inline(never) func readHoisted(_ s: inout AppState) -> Int {
    let top = s.top
    var n = 0
    n += top.sel; n += top.sel; n += top.sel; n += top.sel; n += top.sel
    n += top.sel; n += top.sel; n += top.sel; n += top.sel; n += top.sel
    return n
}
@inline(never) func readOnce(_ s: inout AppState) -> Int { s.top.sel }
@inline(never) func readNone(_ s: inout AppState) -> Int { s.tok }

@Suite struct ZZAccessorProbes {
    @Test func probes() {
        let h = ZZStackDiagTests.hw
        print("DIAG acc size \(MemoryLayout<PGetSet>.size)")
        h("acc get/set read x10") { var s = PGetSet(); _ = readPGetSet(&s) }
        h("acc get/set write x10") { var s = PGetSet(); writePGetSet(&s) }
        h("acc inline-always read x10") { var s = PAlways(); _ = readPAlways(&s) }
        h("acc inline-always write x10") { var s = PAlways(); writePAlways(&s) }
        h("acc transparent read x10") { var s = PTransparent(); _ = readPTransparent(&s) }
        h("acc transparent write x10") { var s = PTransparent(); writePTransparent(&s) }
        h("acc read/modify read x10") { var s = PReadModify(); _ = readPReadModify(&s) }
        h("acc read/modify write x10") { var s = PReadModify(); writePReadModify(&s) }
        let base = playing()
        h("acc AppState none") { var s = base; _ = readNone(&s) }
        h("acc AppState top once") { var s = base; _ = readOnce(&s) }
        h("acc AppState top x10") { var s = base; _ = probeFree(&s) }
        h("acc AppState stored path read x10") { var s = base; _ = readStoredPath(&s) }
        h("acc AppState stored path write x10") { var s = base; writeStoredPath(&s) }
        h("acc AppState hoisted let top x10") { var s = base; _ = readHoisted(&s) }
    }
}

extension ReducerRun {
    var probeTop: Frame {
        mutating get { s.stack[s.stack.count - 1] }
        set { s.stack[s.stack.count - 1] = newValue }
    }
    @inline(never) mutating func probeRunTopRead() -> Int {
        var n = 0
        n += probeTop.sel; n += probeTop.sel; n += probeTop.sel; n += probeTop.sel; n += probeTop.sel
        n += probeTop.sel; n += probeTop.sel; n += probeTop.sel; n += probeTop.sel; n += probeTop.sel
        return n
    }
    @inline(never) mutating func probeRunTopWrite() {
        probeTop.sel += 1; probeTop.sel += 1; probeTop.sel += 1; probeTop.sel += 1; probeTop.sel += 1
        probeTop.sel += 1; probeTop.sel += 1; probeTop.sel += 1; probeTop.sel += 1; probeTop.sel += 1
    }
    @inline(never) mutating func probeRunNone() -> Int { s.tok }
}
@Suite struct ZZRunTopProbes {
    @Test func probes() {
        let base = playing()
        ZZStackDiagTests.hw("acc run none") { var r = ReducerRun(base, .tick, ZZStackDiagTests.e); _ = r.probeRunNone() }
        ZZStackDiagTests.hw("acc run s.top x10") { var r = ReducerRun(base, .tick, ZZStackDiagTests.e); _ = r.probeMethod() }
        ZZStackDiagTests.hw("acc run mutating-get top read x10") { var r = ReducerRun(base, .tick, ZZStackDiagTests.e); _ = r.probeRunTopRead() }
        ZZStackDiagTests.hw("acc run mutating-get top write x10") { var r = ReducerRun(base, .tick, ZZStackDiagTests.e); r.probeRunTopWrite() }
    }
}
