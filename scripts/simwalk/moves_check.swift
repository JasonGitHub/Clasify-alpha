// The moving-screen check: pure Swift, no Apple framework, so moves_test.swift runs it on made-up
// frames. film_moves.swift gives it the frames of a film of `-SimWalkMoves run`.
//
// The rule: outside the moves we want, a frame shows what a fresh draw of its state shows.
// Moves we want: the main cover's pan, its 0.6 s fade to one new cover, the letter box, the
// scroll bar, the slide between screens, and the doors of Cover Flow.
// No Foundation: its first import is slow on a busy runner (see film_reader.h).
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// What one film frame shows.
struct Shot {
    /// The frame's number in the film.
    var n = 0
    var t: Double
    /// The strip above the device's screen (SimWalkMoves.mark): the part, the selected row, the first row.
    var part: Int, sel: Int, off: Int
    /// The main cover's mean color, and the place of its white line in film pixels.
    var cover: [Double], line: Double?
    /// The left part of the six list rows, and the whole screen under the title bar, as grey cells.
    var rows: [[UInt8]], screen: [UInt8]
}

enum Part: Int { case none, start, slow, turn, rest, menu, opening, flow, closing, menuAgain, slowLight, turnLight, restLight }

/// The limits. Why each has its value is in the pull request.
enum Limit {
    static let color = 7.0          // colors nearer than this are one cover
    static let plateau = 0.15       // seconds a color holds to count as a cover that shows
    static let back = 0.08          // how far a fade may turn back, of its whole way
    static let offLine = 25.0       // how far a fade's color may be from the line between its two covers
    static let cut = 0.25           // a fade shorter than this is a cut (the real one takes 0.6 s)
    static let lineJump = 14.0      // film pixels; the pan moves about 26 a second
    static let panTime = 1.5, panLeast = 10.0  // in each 1.5 s the line moves at least so many pixels
    static let bare = 0.5           // seconds that the start may show no cover's color
    static let cell = 40            // grey levels that make a cell different
    static let row = 0.03           // the part of a row's cells that may differ
    static let screenSame = 0.01, screenOther = 0.05
    static let arrive = 1.0         // seconds for the doors (0.5 and 0.35) and the late names
    static let hold = 0.03          // seconds that a state of the slow turn holds in the film
    static let missing = 15         // selected songs that the film of the slow turn may lack (9 on a slow Mac)
    static let startShots = 60, turnShots = 100, doorShots = 4
    static let turnStates = 0.3     // the part of the list's states that the film must have
    static let halves = 0.2         // how much the menu's right half and Cover Flow's must differ
    static let columns = 36         // of the whole screen's cells
    static let rounds = 3           // Cover Flow opens and closes
    static let late = 0.25          // seconds that the list may be behind the store
}

struct Report {
    var lines: [String] = [], faults = 0, notChecked = 0
    /// Frames to look at: each fault names one, the first three are kept (film_moves.swift gives them to film_tool).
    var frames: [Int] = []
    mutating func fault(_ s: String, _ shot: Shot) {
        faults += 1
        if faults <= 25 { lines.append("  FAULT " + s) }
        if frames.count < 3, !frames.contains(shot.n) { frames.append(shot.n) }
    }
    mutating func skip(_ s: String) { notChecked += 1; lines.append("  NOT CHECKED " + s) }
    mutating func say(_ s: String) { lines.append("  " + s) }
    var ok: Bool { faults == 0 && notChecked == 0 }
    var word: String { faults > 0 ? "RED, \(faults) faults" : notChecked > 0 ? "RED, not checked" : "ok" }
}

/// `x` with `n` digits after the point.
func f(_ x: Double, _ n: Int = 3) -> String {
    guard x.isFinite else { return "\(x)" }
    let ten = (0..<n).reduce(1) { p, _ in p * 10 }, all = Int((abs(x) * Double(ten)).rounded())
    let part = String(all % ten)
    return (x < 0 && all > 0 ? "-" : "") + String(all / ten)
        + (n > 0 ? "." + String(repeating: "0", count: n - part.count) + part : "")
}
func distance(_ a: [Double], _ b: [Double]) -> Double { zip(a, b).reduce(0) { $0 + ($1.0 - $1.1) * ($1.0 - $1.1) }.squareRoot() }
/// The part of the cells that differ.
func differs(_ a: [UInt8], _ b: [UInt8]) -> Double {
    guard a.count == b.count, !a.isEmpty else { return 1 }
    var n = 0
    a.withUnsafeBufferPointer { a in b.withUnsafeBufferPointer { b in
        for i in 0..<a.count where abs(Int(a[i]) - Int(b[i])) > Limit.cell { n += 1 }
    } }
    return Double(n) / Double(a.count)
}
func longestGap(_ shots: [Shot]) -> Double { zip(shots, shots.dropFirst()).map { $1.t - $0.t }.max() ?? 0 }

// MARK: Main menu at the app's start

func checkStart(_ all: [Shot]) -> Report {
    var r = Report()
    let shots = all.filter { $0.part == Part.start.rawValue }
    let gap = longestGap(shots)
    r.say("\(shots.count) frames, longest gap \(f(gap)) s")
    guard shots.count >= Limit.startShots, let first = shots.first, let last = shots.last, last.t - first.t > 4 else {
        r.skip("fewer than \(Limit.startShots) frames, or under 4 s"); return r
    }
    // The covers that show: runs of frames with one color.
    struct Cover { var from: Int, to: Int, color: [Double] }
    var covers: [Cover] = [], i = 0
    while i < shots.count {
        var j = i
        while j + 1 < shots.count, distance(shots[j + 1].cover, shots[i].cover) < Limit.color { j += 1 }
        if shots[j].t - shots[i].t >= Limit.plateau || j == shots.count - 1 {
            covers.append(Cover(from: i, to: j, color: shots[(i + j) / 2].cover)); i = j + 1
        } else { i += 1 }
    }
    // Where a fade turns back the color stands still for a moment: that is no cover that shows.
    for k in covers.indices.dropFirst().dropLast().reversed()
    where shots[covers[k].to].t - shots[covers[k].from].t < 0.5 && distance(covers[k - 1].color, covers[k + 1].color) < Limit.color * 1.5 {
        covers.remove(at: k)
    }
    for c in covers { r.say("cover \(c.color.map { f($0, 0) }.joined(separator: " ")) from \(f(shots[c.from].t - first.t)) to \(f(shots[c.to].t - first.t)) s") }
    // The frames before the first cover holds. iOS brings the app in from black, longer on a slow
    // Mac, so they may be paler or darker than the cover. Another cover's hue is a fault, and so is
    // a menu that stays without a cover's color.
    if let one = covers.first, one.from > 0 {
        func hue(_ c: [Double]) -> [Double] { let grey = c.reduce(0, +) / Double(c.count); return c.map { $0 - grey } }
        let own = hue(one.color), size = own.reduce(0) { $0 + $1 * $1 }, lead = shots[..<one.from]
        var bare = first
        r.say("before it \(lead.count) frames, the first is \(first.cover.map { f($0, 0) }.joined(separator: " "))")
        for shot in lead {
            let seen = hue(shot.cover), part = min(max(zip(seen, own).reduce(0) { $0 + $1.0 * $1.1 } / max(size, 1), 0), 1)
            if distance(seen, own.map { $0 * part }) > Limit.offLine { r.fault("at \(f(shot.t - first.t)) s another cover shows before the first one", shot); break }
            if part < 0.5 { bare = shot }
        }
        if bare.t - first.t > Limit.bare { r.fault("no cover shows until \(f(bare.t - first.t)) s", bare) }
    }
    // Each cover of the walk has a white line, so a color that holds with none is an empty box.
    // Under half of the frames: the start of the fade can still count as the box's color.
    if let one = covers.first, shots[one.from...one.to].filter({ $0.line != nil }).count * 2 < one.to - one.from + 1, shots[one.to].t - first.t > Limit.bare {
        r.fault("no cover shows until \(f(shots[one.to].t - first.t)) s, only a color with no line", shots[one.to])
    }
    for (k, (p, q)) in zip(covers, covers.dropFirst()).enumerated() {
        let way = shots[p.to...q.from], at = f(shots[p.to].t - first.t), length = distance(p.color, q.color)
        if length < Limit.color * 1.5 {
            let most = way.map { distance($0.cover, p.color) }.max() ?? 0
            if most >= Limit.color { r.fault("at \(at) s another cover comes in and goes away again (color moves \(f(most, 0)) and back, in \(way.count) frames)",
                        way.max { distance($0.cover, p.color) < distance($1.cover, p.color) } ?? shots[p.to]) }
            continue
        }
        if covers[...k].dropLast().contains(where: { distance($0.color, q.color) < Limit.color * 1.5 }) {
            r.fault("at \(at) s the main menu fades back to a cover it showed before", shots[q.from])
        }
        var far = 0.0, most = 0.0, off = 0.0, back = shots[p.to], third = back
        for shot in way {
            // A plain loop: as one expression it took the compiler 4 s, on a busy runner far more.
            var along = 0.0
            for i in p.color.indices { along += (shot.cover[i] - p.color[i]) * (q.color[i] - p.color[i]) }
            let part = along / (length * length)
            let beside = distance(shot.cover, zip(p.color, q.color).map { $0 + part * ($1 - $0) })
            far = max(far, part)
            if far - part > most { most = far - part; back = shot }
            if beside > off { off = beside; third = shot }
        }
        if most > Limit.back { r.fault("the fade at \(at) s turns back by \(f(most * 100, 0)) %", back) }
        if off > Limit.offLine { r.fault("the fade at \(at) s shows a third cover (\(f(off, 0)) off the line)", third) }
        let time = shots[q.from].t - shots[p.to].t
        if time < Limit.cut { r.fault("the cover at \(at) s changes in \(f(time)) s, with no fade", shots[q.from]) }
    }
    // The pan: the white line of the cover that shows moves slowly, with no jump.
    var jumps = 0, lines = 0
    for c in covers {
        for (a, b) in zip(shots[c.from...c.to], shots[c.from...c.to].dropFirst()) {
            guard let x = a.line, let y = b.line else { continue }
            lines += 1
            if b.t - a.t < 0.2, abs(x - y) > Limit.lineJump {
                jumps += 1
                r.fault("the cover jumps \(f(y - x, 0)) pixels at \(f(b.t - first.t)) s", b)
            }
        }
    }
    // It also has to move: a cover that stands still is no pan.
    var least = Double.infinity, still: (x: Double, shot: Shot)?
    for c in covers {
        let seen = shots[c.from...c.to].filter { $0.line != nil }
        var k = 0
        for (i, a) in seen.enumerated() {
            while k < seen.count, seen[k].t - a.t < Limit.panTime { k += 1 }
            guard k < seen.count else { break }
            // From the most left to the most right place: one cover pans to and fro, and may turn here.
            let places = seen[i...k].compactMap(\.line), far = (places.max() ?? 0) - (places.min() ?? 0)
            if far < least { least = far; still = (a.t - first.t, a) }
        }
    }
    r.say("the pan was read in \(lines) steps, \(jumps) jumps")
    if let still {
        r.say("in \(Limit.panTime) s it moves \(f(least, 0)) pixels or more")
        if least < Limit.panLeast { r.fault("the cover stands still at \(f(still.x)) s: \(f(least, 0)) pixels in \(Limit.panTime) s", still.shot) }
    } else { r.skip("no cover shows for \(Limit.panTime) s with its line") }
    if lines < Limit.startShots / 2 { r.skip("the cover's line shows in too few frames") }
    return r
}

// MARK: Songs

/// `moved`: how many steps of the fast turns moved the list, from the walk's log. The film may miss some.
func checkSongs(_ all: [Shot], moved: Int, light: Bool = false, count: Int = 78, shown: Int = 6) -> Report {
    var r = Report()
    let (slowPart, turnPart, restPart): (Part, Part, Part) = light ? (.slowLight, .turnLight, .restLight) : (.slow, .turn, .rest)
    // Rest pictures: the last frame of each state of the slow turn that held for `Limit.hold`.
    var plain: [[[UInt8]]] = Array(repeating: [], count: count), chosen = plain
    let slow = all.filter { $0.part == slowPart.rawValue }
    var from = 0
    for i in slow.indices {
        let ends = i + 1 == slow.count || slow[i + 1].sel != slow[i].sel || slow[i + 1].off != slow[i].off
        guard ends else { continue }
        let until = i + 1 < slow.count ? slow[i + 1].t : slow[i].t
        if until - slow[from].t >= Limit.hold {
            for (k, row) in slow[i].rows.enumerated() where slow[i].off + k < count {
                if slow[i].off + k == slow[i].sel { chosen[slow[i].sel].append(row) } else { plain[slow[i].off + k].append(row) }
            }
        }
        from = i + 1
    }
    let have = plain.filter { !$0.isEmpty }.count, haveChosen = chosen.filter { !$0.isEmpty }.count
    // The same row at rest in other places of the list: how much a true row differs from itself.
    let own = plain.flatMap { pics in pics.dropFirst().map { differs($0, pics[0]) } }.sorted()
    r.say("slow turn: \(slow.count) frames, rest pictures of \(have) songs and \(haveChosen) selected; one song differs from itself by "
        + "\(f((own.isEmpty ? 0 : own[own.count / 2]) * 100, 1)) % (middle), \(f((own.last ?? 0) * 100, 1)) % (most)")
    let firsts = plain.compactMap(\.first)
    let apart = firsts.indices.flatMap { i in firsts[(i + 1)...].map { differs(firsts[i], $0) } }.min() ?? 0
    r.say("the two songs that look most alike differ by \(f(apart * 100, 1)) %")
    guard have == count, haveChosen >= count - Limit.missing else { r.skip("too many songs have no rest picture"); return r }

    // A row's nearest rest picture, for each song: plain and selected.
    func check(_ shot: Shot) -> (off: Int, bad: [Int], most: Double, selected: [Int]) {
        var best = (off: 0, bad: Array(0..<shown), most: 1.0, selected: [Int](), sum: Double.infinity)
        // The strip's state first; any other place of the list only when that one does not fit.
        let places = 0...(count - shown), near = places.filter { $0 == shot.off } + places.filter { $0 != shot.off }
        for off in near {
            var bad: [Int] = [], most = 0.0, sum = 0.0, selected: [Int] = []
            for (k, row) in shot.rows.enumerated() {
                let p = plain[off + k].map { differs($0, row) }.min() ?? 1, c = chosen[off + k].map { differs($0, row) }.min() ?? 1
                let d = min(p, c)
                if c < p { selected.append(off + k) }
                if d > Limit.row { bad.append(k) }
                most = max(most, d); sum += d
            }
            if bad.count < best.bad.count || (bad.count == best.bad.count && sum < best.sum) { best = (off, bad, most, selected, sum) }
            if bad.isEmpty { break }
        }
        return (best.off, best.bad, best.most, best.selected)
    }
    // The Simulator may drop a step of the slow turn: a frame that selects that song is not read.
    func known(_ shot: Shot) -> Bool { chosen.indices.contains(shot.sel) && !chosen[shot.sel].isEmpty }
    let turned = all.filter { $0.part == turnPart.rawValue }, fast = turned.filter(known)
    if fast.count < turned.count { r.say("\(turned.count - fast.count) frames are not read: their selected song has no rest picture (songs \(chosen.indices.filter { chosen[$0].isEmpty }.map(String.init).joined(separator: " ")))") }
    var asked = 0, was = (-1, -1), states: [(t: Double, sel: Int, off: Int)] = [], worst: [Double] = [], drawn = Set<Int>()
    var late = 0
    /// A step may be drawn one frame before the strip has it: a place on the way to the strip's next one.
    func ahead(_ shot: Shot, _ sel: Int, _ off: Int) -> Bool {
        guard let next = turned.first(where: { $0.t > shot.t && ($0.sel, $0.off) != (shot.sel, shot.off) }), next.t < shot.t + 0.1 else { return false }
        return (min(shot.sel, next.sel)...max(shot.sel, next.sel)).contains(sel) && (min(shot.off, next.off)...max(shot.off, next.off)).contains(off)
    }
    for shot in turned where (shot.sel, shot.off) != was { asked += 1; was = (shot.sel, shot.off); states.append((shot.t, shot.sel, shot.off)) }
    var unread = 0
    for shot in fast {
        let c = check(shot), last = states.lastIndex { $0.t <= shot.t - Limit.late } ?? 0
        // One row fits no picture, and it is the selected song of a late state: that song has no rest picture.
        if c.bad.count == 1, c.selected.isEmpty, chosen[c.off + c.bad[0]].isEmpty,
           states[last...].contains(where: { $0.t <= shot.t && $0.off == c.off && $0.sel == c.off + c.bad[0] }) || ahead(shot, c.off + c.bad[0], c.off) {
            unread += 1
            continue
        }
        worst.append(c.most); drawn.insert(c.off)
        if c.off != shot.off { late += 1 }
        // The list may draw a state a little late, but not stand still: its place is one the store
        // had in the last `Limit.late` seconds.
        if c.bad.isEmpty, c.selected.count == 1, !states[last...].contains(where: { $0.t <= shot.t && $0.off == c.off && $0.sel == c.selected[0] }),
           !ahead(shot, c.selected[0], c.off) {
            r.fault("\(f(shot.t)) s: the list shows first row \(c.off), selected \(c.selected[0]): not a state of the last \(Limit.late) s (now \(shot.off) and \(shot.sel))", shot)
        }
        if !c.bad.isEmpty {
            r.fault("\(f(shot.t)) s, first row \(shot.off), selected \(shot.sel): rows \(c.bad.map { String($0 + 1) }.joined(separator: " ")) are not one song at rest (\(f(c.most * 100, 0)) % of a row differs)", shot)
            if r.faults <= 2 { r.lines += picture(shot.rows[c.bad[0]]) }
        } else if c.selected.count != 1 {
            r.fault("\(f(shot.t)) s, first row \(shot.off): \(c.selected.count) rows are selected", shot)
        }
    }
    worst.sort()
    func at(_ p: Double) -> String { worst.isEmpty ? "-" : f(worst[min(worst.count - 1, Int(Double(worst.count) * p))] * 100, 1) }
    r.say("fast turns: \(fast.count) frames, \(asked) of \(moved) list states (\(max(moved - asked, 0)) dropped), \(late) frames show the state before; the worst row of a frame differs by \(at(0.5)) % (middle), \(at(0.95)) % (95 of 100), \(at(1)) % (most)")
    if unread > 0 { r.say("\(unread) more frames are not read: their late state selects a song with no rest picture") }
    if fast.count - unread < Limit.turnShots { r.skip("only \(fast.count - unread) frames of the fast turns") }
    if moved == 0 || Double(asked) < Double(moved) * Limit.turnStates { r.skip("the film has too few of the list's states") }
    // After each turn the list is at the store's place.
    let rest = all.filter { $0.part == restPart.rawValue && known($0) }
    for shot in rest {
        let c = check(shot)
        if !c.bad.isEmpty || c.off != shot.off || c.selected != [shot.sel] {
            r.fault("at rest \(f(shot.t)) s: first row \(c.off), selected \(c.selected), not \(shot.off) and \(shot.sel); \(c.bad.count) rows wrong (\(f(c.most * 100, 0)) %)", shot)
        }
    }
    r.say("at rest after the turns: \(rest.count) frames")
    if rest.count < 5 { r.skip("too few frames at rest") }
    return r
}

/// A row as text, for the log: the film itself is never uploaded.
func picture(_ row: [UInt8], width: Int = 56) -> [String] {
    let low = Int(row.min() ?? 0), high = max(Int(row.max() ?? 255), low + 1), marks = Array(" .:-=+*#%@")
    return stride(from: 0, to: row.count, by: width).map { y in
        "    |" + String(row[y..<min(y + width, row.count)].map { marks[(Int($0) - low) * 9 / (high - low)] }) + "|"
    }
}

// MARK: Cover Flow

func checkFlow(_ all: [Shot]) -> Report {
    var r = Report()
    var between = ["opening": 0, "closing": 0]
    /// One move: its frames, and how far each is from the screen before it and from the one it ends on.
    func move(_ name: String, _ shots: [Shot], fromStart: (Shot) -> Double, toEnd: (Shot) -> Double) {
        guard let start = shots.first?.t else { return r.skip("\(name): no frame") }
        var left: Double?, there: Double?, seen = 0
        for shot in shots {
            let a = fromStart(shot), b = toEnd(shot), at = f(shot.t - start)
            if left == nil, a > Limit.screenOther { left = shot.t }
            if left != nil, a < Limit.screenSame { r.fault("\(name): at \(at) s the screen before the move is back", shot); left = nil }
            if there == nil, b < Limit.screenSame { there = shot.t }
            if left != nil, there == nil { seen += 1 }
            if there != nil, b > Limit.screenOther { r.fault("\(name): at \(at) s the screen changes after it was in place (\(f(b * 100, 0)) %)", shot); there = nil }
            if there == nil, shot.t - start > Limit.arrive { r.fault("\(name): at \(at) s the screen is not in place (\(f(b * 100, 0)) %)", shot); break }
        }
        r.say("\(name): \(shots.count) frames, \(seen) between the two screens, in place at \(there.map { f($0 - start) } ?? "-") s, longest gap \(f(longestGap(shots))) s")
        if there == nil { r.skip("\(name): no frame shows the screen in place") }
        between[String(name.prefix(7)), default: 0] += seen
    }
    // The parts in order: menu, opening, flow, closing, menuAgain, `Limit.rounds` times.
    var runs: [(Int, [Shot])] = []
    for shot in all where shot.part >= Part.menu.rawValue {
        if runs.last?.0 == shot.part { runs[runs.count - 1].1.append(shot) } else { runs.append((shot.part, [shot])) }
    }
    var rounds = 0
    for (k, run) in runs.enumerated() where run.0 == Part.menu.rawValue && k + 4 < runs.count && runs[k..<k + 5].map(\.0) == [5, 6, 7, 8, 9] {
        rounds += 1
        // The menu's left half: the covers on its right pan.
        func list(_ s: Shot) -> [UInt8] { s.rows.flatMap { $0 } }
        // The menu's cover pans, so its half has no rest picture: it must be about as far from Cover Flow's as before the opening.
        func right(_ s: Shot) -> [UInt8] { s.screen.indices.filter { $0 % Limit.columns > Limit.columns / 2 }.map { s.screen[$0] } }
        guard let menu = run.1.last, let flow = runs[k + 2].1.last else { continue }
        move("opening \(rounds)", runs[k + 1].1, fromStart: { differs(list($0), list(menu)) },
             toEnd: { max(differs(list($0), list(flow)), differs($0.screen, flow.screen)) })
        for shot in runs[k + 2].1 where differs(shot.screen, flow.screen) > Limit.screenOther {
            r.fault("Cover Flow at rest changes (\(f(differs(shot.screen, flow.screen) * 100, 0)) %)", shot); break
        }
        let far = differs(right(menu), right(flow))
        r.say("round \(rounds): the right half differs by \(f(far * 100, 0)) % between the menu and Cover Flow")
        if far < Limit.halves { r.skip("round \(rounds): the right halves are too alike") }
        move("closing \(rounds)", runs[k + 3].1, fromStart: { differs(list($0), list(flow)) },
             toEnd: { differs(right($0), right(flow)) < far / 2 ? 1 : differs(list($0), list(menu)) })
        if let shot = runs[k + 4].1.first(where: { differs(right($0), right(flow)) < far / 2 }) { r.fault("the right half of Cover Flow is on the main menu after it", shot) }
        for shot in runs[k + 4].1 where differs(list(shot), list(menu)) > Limit.screenSame {
            r.fault("the main menu after Cover Flow is not the one before it (\(f(differs(list(shot), list(menu)) * 100, 0)) %)", shot); break
        }
    }
    if rounds < Limit.rounds { r.skip("\(rounds) of \(Limit.rounds) rounds in the film") }
    // The Simulator draws 2 to 5 frames of one move, so the rounds count together.
    for (name, n) in between.sorted(by: { $0.key < $1.key }) {
        r.say("\(name): \(n) frames between the two screens in all rounds")
        if n < Limit.doorShots { r.skip("\(name): only \(n) frames of the move in all rounds") }
    }
    return r
}

/// The whole report and the exit code. `gate` false: it only reports.
func checkAll(_ shots: [Shot], moved: (dark: Int, light: Int), gate: Bool) -> (lines: [String], frames: [String], code: Int32) {
    var lines: [String] = [], frames: [String] = [], ok = true
    for (name, r) in [("main menu at the start", checkStart(shots)), ("Songs, fast turns, Dark", checkSongs(shots, moved: moved.dark)),
                      ("Songs, fast turns, Light", checkSongs(shots, moved: moved.light, light: true)), ("Cover Flow", checkFlow(shots))] {
        lines.append("moving screen, \(name): \(r.word)")
        lines += r.lines
        // "<frame number> <picture name>" for film_tool.
        frames += r.frames.map { "\($0) moving-\(name.lowercased().filter { $0.isLetter })-\($0)" }
        ok = ok && r.ok
    }
    if !ok && !gate { lines.append("moving screen: report only (GATE in darkstart.sh)") }
    return (lines, frames, ok || !gate ? 0 : 1)
}
