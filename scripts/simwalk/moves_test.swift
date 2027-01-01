// Tests of moves_check.swift on made-up frames: the good screen is ok, and each fault is red.
// Runs on any machine: swiftc moves_check.swift moves_test.swift && ./main
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

#if !os(macOS)  // on a Mac film_moves runs it: `film_moves --test`
@main
#endif
enum MovesTest {
    static var failed = 0
    static func expect(_ name: String, _ r: Report, ok: Bool, says: String = "") {
        let good = r.ok == ok && (says.isEmpty || r.lines.contains { $0.contains(says) })
        if !good { failed += 1; print("FAILED \(name): \(r.word)\n" + r.lines.prefix(12).joined(separator: "\n")) }
    }

    static let red = [215.0, 55, 55], blue = [65.0, 75, 225], green = [55.0, 185, 65], hz = 1.0 / 30
    static let blank = [[UInt8]](repeating: [UInt8](repeating: 0, count: 1176), count: 6)
    static func mix(_ a: [Double], _ b: [Double], _ p: Double) -> [Double] { zip(a, b).map { $0 + ($1 - $0) * min(max(p, 0), 1) } }

    static func start(_ color: (Double) -> [Double], line: (Double) -> Double = { 900 + 26 * $0 }, every: Double = hz) -> [Shot] {
        stride(from: 0, to: 6, by: every).map { Shot(t: $0, part: 1, sel: 0, off: 0, cover: color($0), line: line($0), rows: blank, screen: []) }
    }

    /// Song `n`'s row at rest: its own pattern, light text on dark, or on the selection.
    static func row(_ n: Int, _ selected: Bool, shift: Int = 0) -> [UInt8] {
        (0..<1176).map { i in
            let ink = i % 56 < 40 && i / 56 > 5 && i / 56 < 14 && ((i &+ 1) &* (n &* 7_919 &+ 104_729)) >> 5 & 3 == 0
            return ink ? 230 : UInt8((selected ? 110 : 20) + (i + shift) % 3)
        }
    }
    static func list(_ t: Double, _ part: Int, sel: Int, off: Int) -> Shot {
        Shot(t: t, part: part, sel: sel, off: off, cover: red, line: nil, rows: (0..<6).map { row(off + $0, off + $0 == sel, shift: $0) }, screen: [])
    }
    static func songs() -> [Shot] {
        var out: [Shot] = [], t = 0.0, sel = 0, off = 0
        func go(_ d: Int) { sel = min(max(sel + d, 0), 77); off = min(max(off, sel - 5), sel) }
        for d in Array(repeating: 1, count: 78) + Array(repeating: -1, count: 8) { for _ in 0..<4 { out.append(list(t, 2, sel: sel, off: off)); t += hz }; go(d) }
        for d in Array(repeating: -3, count: 60) + Array(repeating: 2, count: 60) { out.append(list(t, 3, sel: sel, off: off)); t += hz; go(d) }
        for _ in 0..<8 { out.append(list(t, 4, sel: sel, off: off)); t += hz }
        return out
    }

    static func songsOf(_ shots: [Shot], moved: Int = 70) -> Report { checkSongs(shots, moved: moved) }

    static func flow(_ see: (_ part: Int, _ at: Double) -> Double, right: ((_ part: Int, _ at: Double) -> Double)? = nil, every: Double = hz) -> [Shot] {
        // Each picture is a part of the way from the menu (0) to Cover Flow (1): that many cells of it.
        var out: [Shot] = [], t = 0.0
        for _ in 0..<Limit.rounds {
            for (part, time) in [(5, 0.6), (6, 1.4), (7, 0.8), (8, 1.2), (9, 0.8)] {
                for at in stride(from: 0, to: time, by: every) {
                    let n = Int(see(part, at) * 1176)
                    let cells = (0..<1176).map { UInt8($0 < n ? 200 : 20) }
                    // The right half may do something else.
                    let m = right?(part, at) ?? see(part, at)
                    let left = see(part, at) * 1152
                    let whole = (0..<1152).map { (i: Int) -> UInt8 in Double(i) < (i % 36 > 18 ? m * 1152 : left) ? 200 : 20 }
                    out.append(Shot(t: t + at, part: part, sel: 0, off: 0, cover: red, line: nil, rows: [cells], screen: whole))
                }
                t += time
            }
        }
        return out
    }
    static func doors(_ part: Int, _ at: Double) -> Double {
        switch part { case 6: min(at / 0.5, 1); case 7: 1; case 8: max(1 - at / 0.35, 0); default: 0 }
    }

    static func main() {
        expect("one cover", checkStart(start { _ in red }), ok: true)
        expect("one fade", checkStart(start { mix(red, blue, ($0 - 1) / 0.6) }), ok: true)
        // #1512: two whole fades that start 0.08 s apart, the first cover again on top.
        expect("a cover comes and goes", checkStart(start { mix(mix(red, blue, ($0 - 1) / 0.6), red, ($0 - 1.08) / 0.6) }), ok: false, says: "goes away again")
        expect("back to the first cover", checkStart(start { $0 < 3 ? mix(red, blue, ($0 - 1) / 0.6) : mix(blue, red, ($0 - 3) / 0.6) }), ok: false, says: "fades back")
        expect("a third cover", checkStart(start { mix(mix(red, green, ($0 - 1) / 0.6), blue, ($0 - 1.2) / 0.6) }), ok: false, says: "third cover")
        expect("no fade", checkStart(start { $0 < 1 ? red : blue }), ok: false, says: "no fade")
        expect("the pan starts again", checkStart(start({ _ in red }, line: { 900 + 26 * ($0 < 2 ? $0 : $0 - 2) })), ok: false, says: "jumps")
        expect("the pan stands still", checkStart(start({ _ in red }, line: { _ in 900 })), ok: false, says: "stands still at 0.000")
        // One cover pans to and fro: a slow Mac films the turn (run 52871851751).
        expect("the pan turns round", checkStart(start({ _ in red }, line: { 900 - 26 * abs($0 - 4) })), ok: true)
        expect("the pan stops", checkStart(start({ _ in red }, line: { 900 + 26 * min($0, 3) })), ok: false, says: "stands still")
        expect("another cover in the first frame", checkStart(start { $0 < 0.01 ? blue : red }), ok: false, says: "before the first one")
        expect("the menu comes in from grey", checkStart(start { mix([210, 210, 210], red, $0 / 0.1) }), ok: true)
        expect("iOS brings the app in slowly", checkStart(start { mix([0, 0, 0], red, 0.7 + $0) }), ok: true)
        expect("no cover for a while", checkStart(start { mix([210, 210, 210], red, $0 / 1.4) }), ok: false, says: "no cover shows until")
        // A grey box that holds, with no white line, is no cover (Codex on #1517).
        expect("a grey box for a second", checkStart(start { mix([210, 210, 210], red, ($0 - 1) / 0.6) }.map { shot in
            var shot = shot; if shot.t < 1 { shot.line = nil }; return shot
        }), ok: false, says: "no cover shows until")
        expect("a grey box for a moment", checkStart(start { mix([210, 210, 210], red, ($0 - 0.3) / 0.6) }.map { shot in
            var shot = shot; if shot.t < 0.3 { shot.line = nil }; return shot
        }), ok: true)
        expect("few frames", checkStart(start({ _ in red }, every: 0.5)), ok: false, says: "NOT CHECKED")

        let good = songs().enumerated().map { i, s in var s = s; s.n = i; return s }
        expect("songs", songsOf(good), ok: true)
        let light = good.map { s in var s = s; s.part = [2: 10, 3: 11, 4: 12][s.part]!; return s }
        expect("the wrong song is selected", songsOf(broken { s in
            let k = (s.sel - s.off + 2) % 6
            s.rows = (0..<6).map { row(s.off + $0, $0 == k, shift: $0) }
        }), ok: false, says: "not a state of the last")
        expect("songs in Light", checkSongs(light, moved: 70, light: true), ok: true)
        expect("no songs in Light", checkSongs(good, moved: 70, light: true), ok: false, says: "NOT CHECKED")
        // The first film: the first row had no rest picture, and that looked like a fault.
        expect("two songs with no rest picture", songsOf(good.filter { !($0.part == 2 && [50, 61].contains($0.sel)) }), ok: true, says: "are not read")
        expect("ten songs with no rest picture", songsOf(good.filter { !($0.part == 2 && $0.sel % 8 == 4) }), ok: true, says: "are not read")
        // A frame that is one state late may select a song with no rest picture (Codex on #1517).
        let lost = good.filter { !($0.part == 2 && [50, 61].contains($0.sel)) }
        let behind = lost.indices.map { i in var s = lost[i]; if s.part == 3, lost[i - 1].part == 3 { s.rows = lost[i - 1].rows }; return s }
        expect("a late row with no rest picture", songsOf(behind), ok: true, says: "are not read")
        let empty = [UInt8](repeating: 20, count: 1176)
        expect("an empty row beside it", songsOf(behind.map { var s = $0; if s.part == 3 { s.rows[0] = empty; s.rows[5] = empty }; return s }), ok: false, says: "are not one song")
        expect("many songs with no rest picture", songsOf(good.filter { !($0.part == 2 && (30...46).contains($0.sel)) }), ok: false, says: "have no rest picture")
        // The list is drawn one frame before the strip has the step.
        expect("the strip is a frame late", songsOf(good.indices.map { i in
            var s = good[i]
            if s.part == 3, good[i - 1].part == 3 { s.sel = good[i - 1].sel; s.off = good[i - 1].off }
            return s
        }), ok: true)
        func broken(_ change: (inout Shot) -> Void) -> [Shot] {
            var shots = good
            for i in shots.indices where shots[i].part == 3 && i % 10 == 0 { change(&shots[i]) }
            return shots
        }
        // #1510: a row that stays under another one.
        expect("two songs in one row", songsOf(broken { s in s.rows[2] = zip(s.rows[2], row((s.off + 30) % 78, false)).map { max($0, $1) } }), ok: false, says: "rows 3 are not")
        expect("a row of another place", songsOf(broken { s in s.rows[4] = row((s.off + 30) % 78, false) }), ok: false, says: "rows 5 are not")
        expect("an empty row", songsOf(broken { s in s.rows[0] = [UInt8](repeating: 20, count: 1176) }), ok: false, says: "rows 1 are not")
        expect("two selected rows", songsOf(broken { s in let k = s.sel == s.off ? 1 : 0; s.rows[k] = row(s.off + k, true) }), ok: false, says: "selected")
        expect("the state before", songsOf(good.indices.map { i in
            var s = good[i]; if s.part == 3, good[i - 1].part == 3 { s.rows = good[i - 1].rows }; return s }), ok: true)
        expect("wrong place at rest", songsOf(good.map { var s = $0; if s.part == 4 { s.off += 1 }; return s }), ok: false, says: "at rest")
        let frozen = good.first { $0.part == 3 }!.rows
        expect("a list that stands still", songsOf(good.map { var s = $0; if s.part == 3 { s.rows = frozen }; return s }), ok: false, says: "not a state of the last")
        expect("few list states", songsOf(good, moved: 400), ok: false, says: "NOT CHECKED")
        expect("no slow turn", songsOf(good.filter { $0.part != 2 }), ok: false, says: "NOT CHECKED")

        expect("doors", checkFlow(flow(doors)), ok: true)
        expect("the menu flashes", checkFlow(flow { $0 == 6 && abs($1 - 0.3) < 0.02 ? 0 : doors($0, $1) }), ok: false, says: "is back")
        expect("a jump after the doors", checkFlow(flow { $0 == 6 && abs($1 - 0.8) < 0.02 ? 0.6 : doors($0, $1) }), ok: false, says: "after it was in place")
        expect("never in place", checkFlow(flow { $0 == 8 ? max(doors($0, $1), 0.2) : doors($0, $1) }), ok: false, says: "not in place")
        expect("few frames of the doors", checkFlow(flow(doors, every: 0.5)), ok: false, says: "NOT CHECKED")
        expect("the end of the doors is missing", checkFlow(flow(doors).filter { s in
            // The first 0.32 s of each move only.
            let at = s.t.truncatingRemainder(dividingBy: 4.8)
            return !(s.part == 6 && at > 0.6 + 0.32) && !(s.part == 8 && at > 2.8 + 0.32)
        }), ok: false, says: "no frame shows")
        expect("the right half flashes late in the opening", checkFlow(flow(doors, right: { $0 == 6 && $1 > 0.8 && $1 < 0.9 ? 0 : doors($0, $1) })), ok: false, says: "after it was in place")
        expect("the right half stays in the closing", checkFlow(flow(doors, right: { $0 == 8 ? 1 : doors($0, $1) })), ok: false, says: "not in place")
        expect("the right half stays for good", checkFlow(flow(doors, right: { $0 == 8 || $0 == 9 ? 1 : doors($0, $1) })), ok: false, says: "is on the main menu after it")
        expect("no right half to compare", checkFlow(flow(doors, right: { _, _ in 1 })), ok: false, says: "too alike")
        expect("the right half of Cover Flow is back", checkFlow(flow(doors, right: { $0 == 8 && $1 > 0.8 && $1 < 0.9 ? 1 : doors($0, $1) })), ok: false, says: "after it was in place")
        expect("another menu after", checkFlow(flow { $0 == 9 ? 0.1 : doors($0, $1) }), ok: false, says: "not the one before")
        print(failed == 0 ? "moves_test: ok" : "moves_test: \(failed) FAILED")
        exit(failed == 0 ? 0 : 1)
    }
}
