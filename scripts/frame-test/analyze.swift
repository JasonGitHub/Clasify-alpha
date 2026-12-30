// CLA-196 (the window frame test): checks the captured frames of each Body switch.
// Usage: analyze <frames dir> <app stdout> <capture stdout> <report.csv>
// For each switch (a "switch n" line in the app's log), it looks at the frames from the switch to
// 1.2 s after it, and fails on:
//   - EMPTY: a frame with no device (fewer than 2000 non-magenta pixels);
//   - CENTER: on a frame where the device is more than 300 pt tall, its center more than 8 pt
//     from the center at rest just before the switch (the window keeps the device's center), or
//     before the test's window move, shifted by that move;
//   - EDGE: the device's box within 1 pt of the device window's edge (the window cuts it).
//   - BODY_NEW_EARLY and TURN_LATE: see below.
// And on the shadow (Jason 12:38 JST 12-04: "check shadow when we do a new spin"): the magenta
// pixels darkened by more than 3 %. Limits from the good run on main 545879a (CTO 12-04):
//   - SHADOW_FAR: a shadow pixel more than 64 pt from the device's box (good: 35 to 48), so no
//     window-shaped strip and no leftover of the old body;
//   - SHADOW_MISSING: fewer than 60 shadow pixels per column of the device (good: 94 to 409);
//   - SHADOW_NARROW: the shadow less than 1.05 times as wide as the device (good: 1.11 to 1.69),
//     so a shadow as wide as the body, with nothing outside it, fails by itself;
//   - SHADOW_JUMP: the shadow's mean strength changes by more than 0.03 from the frame before
//     (good: at most 0.017), from the frame at rest before the switch on; not across a stall,
//     nor across a capture gap over 100 ms while the app drew (it prints how many it skipped);
//   - SHADOW_DOUBLE: the shadow's mean strength more than 1.6 times the one at rest before the
//     switch: two shadows on top of each other (the 2D device's and the 3D body's).
// Two shadow lines are notes, not failures (CLA-299, Jason 01:01 JST 12-15 "C + quieter test";
// CTO ruling of 12-14). The Metal frame can land after the SwiftUI change (frametest-metal-lag):
//   - known line: on a "body" or "top" switch, one frame whose only marks are shadow marks with
//     SHADOW_MISSING, then a next frame whose only mark (if any) is SHADOW_JUMP, both within 400 ms
//     of the switch, once per switch. On a chain or double, a second time, or MISSING on two frames,
//     it stays a failure;
//   - late frame: a frame whose only mark is SHADOW_JUMP, with a step of at most 0.05, where the
//     device's box is 2 times as wide as the frame before or more (or half as wide): a capture
//     that skipped part of the turn. Steps in 7 runs: at most 0.021 below 2 times, 0.031 above.
// It writes one CSV row per frame and prints each failure and note. Exit 1 on any failure.
import CoreGraphics
import Foundation
import ImageIO

let arguments = CommandLine.arguments
guard arguments.count == 5 else {
    print("usage: analyze <frames dir> <app stdout> <capture stdout> <report.csv>")
    exit(1)
}
let framesDir = URL(fileURLWithPath: arguments[1], isDirectory: true)

/// Numbers after `key=` in a line: "a,b,cxd" gives [a, b, c, d].
func numbers<S: StringProtocol>(_ line: S, _ key: String) -> [Double]? {
    guard let range = line.range(of: " \(key)=") else { return nil }
    let rest = line[range.upperBound...].prefix { $0 != " " }
    let parts = rest.split(whereSeparator: { $0 == "," || $0 == "x" }).compactMap { Double($0) }
    return parts.isEmpty ? nil : parts
}
func time<S: StringProtocol>(_ line: S) -> Double? { numbers(line, "t")?.first }

let appLines = (try? String(contentsOfFile: arguments[2], encoding: .utf8))?.split(separator: "\n").filter { $0.hasPrefix("FRAMETEST") } ?? []
let captureLines = (try? String(contentsOfFile: arguments[3], encoding: .utf8))?.split(separator: "\n") ?? []
guard let captureLine = captureLines.first(where: { $0.hasPrefix("CAPTURE area=") }),
      let area = numbers(" " + captureLine.dropFirst("CAPTURE".count), "area"), area.count == 4
else {
    print("FAIL no CAPTURE area line")
    exit(1)
}
// Switch times, and the window's frame over time: (time, left, top, width, height) in screen
// points from the top left. The app's lines give Cocoa frames (y up) and the screen's top.
let switches = appLines.filter { $0.contains(" switch ") }.compactMap { time(" " + $0.dropFirst("FRAMETEST".count)) }
let kinds = appLines.filter { $0.contains(" switch ") }.map { $0.split(separator: " ").last.map(String.init) ?? "" }
var windows: [(t: Double, x: Double, y: Double, w: Double, h: Double)] = []
for raw in appLines {
    let line = " " + raw.dropFirst("FRAMETEST".count)
    guard let t = time(line), let screenTop = numbers(line, "screenTop")?.first, let f = numbers(line, "window"), f.count == 4,
          f[2] > 0 else { continue }
    windows.append((t, f[0], screenTop - f[1] - f[3], f[2], f[3]))
}
for raw in appLines where raw.contains(" windowRoom ") {
    // "frame=a,b,cxd->e,f,gxh" in Cocoa points; the screen's top comes from the last draw line.
    let line = " " + raw.dropFirst("FRAMETEST".count)
    // Split on "->" first: "cxd->e" is not one number. The new frame is the part after it.
    guard let t = time(line), let range = line.range(of: " frame=") else { continue }
    let token = line[range.upperBound...].prefix { $0 != " " }
    let after = token.components(separatedBy: "->").last ?? ""
    let new = after.split(whereSeparator: { $0 == "," || $0 == "x" }).compactMap { Double($0) }
    guard new.count == 4 else { continue }
    let top = appLines.reversed().lazy.compactMap { numbers(" " + $0.dropFirst("FRAMETEST".count), "screenTop")?.first }.first ?? 0
    windows.append((t, new[0], top - new[1] - new[3], new[2], new[3]))
}
windows.sort { $0.t < $1.t }
// The test moves the window (`FrameTest.lowerWindow` and `raiseWindow`, "moveWindow window=" with the new Cocoa
// frame). The capture can save a torn frame just after that move as its last frame before the next
// switch (1f128e5's first run: the device at two places, 16 pt off). So for a switch after a move,
// the center at rest is the last frame before the move, shifted by the window's move.
var moves: [(t: Double, dx: Double, dy: Double)] = []
for raw in appLines where raw.contains(" moveWindow ") {
    let line = " " + raw.dropFirst("FRAMETEST".count)
    guard let t = time(line), let f = numbers(line, "window"), f.count == 4, let before = windows.last(where: { $0.t < t }) else { continue }
    // The screen's top as the windowRoom lines take it: the last one logged (early draw lines say 0).
    let top = appLines.reversed().lazy.compactMap { numbers(" " + $0.dropFirst("FRAMETEST".count), "screenTop")?.first }.first ?? 0
    moves.append((t, f[0] - before.x, (top - f[1] - f[3]) - before.y))
}
print("switches: \(switches.count), window frames in the log: \(windows.count)")
// The app runs 10 Body switches (4 of them in 2 quick pairs: the second pick just after or just
// before the first spin's end) and 7 color turns (3 on the Nano, 2 on the Classic at the screen's
// top, 2 with its window lowered), then a Body switch to the Nano and one to the Classic near the
// menu bar ("top"), then logs "done". Less means it stopped, and the missing switches were never
// checked.
let expected = 19
guard switches.count == expected, appLines.contains(where: { $0.hasSuffix(" done") }) else {
    print("FAIL \(switches.count) of \(expected) switches in the app's log, done: \(appLines.contains { $0.hasSuffix(" done") })")
    exit(1)
}

struct Shot {
    let time: Double, name: String
    var pixels = 0
    var box = CGRect.null
    var shadow = Shadow()
}

/// The shadow on the magenta: its pixels, their box, their mean strength (how much darker than
/// the background, 0 to 1), and the farthest pixel's distance from the device's box.
struct Shadow {
    var pixels = 0
    var box = CGRect.null
    var strength = 0.0
    var far = 0.0
}

/// The device's pixels: everything that is not magenta (the background, and the shadow on it).
/// And the shadow: the magenta pixels darker than the background by more than 3 %.
func measure(_ url: URL) -> (Int, CGRect, Shadow)? {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        return nil
    }
    let w = image.width, h = image.height
    var bytes = [UInt8](repeating: 0, count: w * h * 4)
    let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
        guard let context = CGContext(
            data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return true
    }
    guard drawn else { return nil }
    var rows = [Int](repeating: 0, count: h), cols = [Int](repeating: 0, count: w), total = 0
    var shade = [Double](repeating: 0, count: w * h)  // each magenta pixel's shadow strength
    for y in 0..<h {
        for x in 0..<w {
            let i = (y * w + x) * 4
            let r = Int(bytes[i]), g = Int(bytes[i + 1]), b = Int(bytes[i + 2])
            // Magenta, or the shadow on it: no green, red and blue equal. The pink Nano (about
            // 171,66,129) has green and is not equal, so it stays the device.
            if g < 24 && abs(r - b) < 30 && r > g + 50 {
                shade[y * w + x] = max(0, (255 - Double(r + b) / 2) / 255)  // the background is 255,0,255
                continue
            }
            rows[y] += 1; cols[x] += 1; total += 1
        }
    }
    guard let top = rows.firstIndex(where: { $0 > 3 }), let bottom = rows.lastIndex(where: { $0 > 3 }),
          let left = cols.firstIndex(where: { $0 > 3 }), let right = cols.lastIndex(where: { $0 > 3 })
    else { return (total, .null, Shadow()) }
    var shadow = Shadow(), sum = 0.0
    var (minX, minY, maxX, maxY) = (w, h, -1, -1)
    for y in 0..<h {
        for x in 0..<w where shade[y * w + x] > 0.03 {
            shadow.pixels += 1; sum += shade[y * w + x]
            (minX, minY, maxX, maxY) = (min(minX, x), min(minY, y), max(maxX, x), max(maxY, y))
            let dx = max(left - x, x - right, 0), dy = max(top - y, y - bottom, 0)
            shadow.far = max(shadow.far, Double(max(dx, dy)))
        }
    }
    if shadow.pixels > 0 {
        shadow.strength = sum / Double(shadow.pixels)
        shadow.box = CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }
    return (total, CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1), shadow)
}

let names = ((try? FileManager.default.contentsOfDirectory(atPath: framesDir.path)) ?? []).filter { $0.hasSuffix(".png") }.sorted()
var shots: [Shot] = names.compactMap { name in
    let parts = name.dropLast(4).split(separator: "_")
    guard parts.count == 2, let t = Double(parts[1]) else { return nil }
    return Shot(time: t, name: name)
}
// Only the frames near a switch, and the frame at rest before each, are measured.
let near = { (t: Double) in switches.contains { t >= $0 - 0.6 && t <= $0 + 1.4 } }
// The capture saves only changed frames, so the device at rest is the last frame before each
// switch, however old it is: measure it too.
// A window move shows in the capture before the app's log line for it: about 115 ms on #587's
// runs, 480 ms on #708's (12-12, five Mac runs at once: the frame 0.48 s before "moveWindow"
// already had the moved device, so the move counted twice and switch 19 "pushed 64 pt"). So the
// frame at rest before a move is the last one at least `moveSlack` before it with the device at
// its full size: within 2 pt of the widest device in the 3 s before (a spin only narrows the
// device), so not a frame of the color spin before it. The window keeps the device's center
// through a spin, so any such frame has the center at rest.
let moveSlack = 1.0

/// Each 3D frame the app drew, with its turn in degrees.
let draws: [(t: Double, angle: Double)] = appLines.compactMap { raw in
    guard raw.contains(" draw "), raw.contains(" drew=true ") else { return nil }
    let line = " " + raw.dropFirst("FRAMETEST".count)
    guard let t = time(line), let angle = numbers(line, "angle")?.first else { return nil }
    return (t, angle)
}
/// CLA-451: the app can draw nothing for a second (a STALL) while the device turns, so that the next
/// switch comes right after the turn. Then the last frame before it shows a turned device (run
/// 52714848237, switch 11: 297 of 388 pt wide, its center 4.5 pt off). So the device at rest is the last
/// frame before the switch that was not taken in a turn: the app's last draw before it at less than 15
/// degrees, where the center is at most 2 pt off. A quick second pick keeps its frame at the spin's end.
func atRest(_ time: Double, _ draws: [(t: Double, angle: Double)]) -> Bool {
    abs(draws.last { $0.t <= time }?.angle ?? 0) < 15
}

/// The last frame before switch `at` and the center at rest, from the last frame `atRest` before it.
/// After a window `move`, both come from the last full-size frame at least `moveSlack` before the
/// move, the center shifted by the move.
func restCenter(_ shots: [Shot], at: Double, move: (t: Double, dx: Double, dy: Double)?,
                draws: [(t: Double, angle: Double)]) -> (Shot, CGPoint)? {
    let rest: Shot?
    if let move {
        let before = shots.filter { $0.time < move.t - moveSlack && $0.time >= move.t - moveSlack - 3 && !$0.box.isNull }
        guard let widest = before.max(by: { $0.box.width < $1.box.width })?.box.size else { return nil }
        rest = before.last { abs($0.box.width - widest.width) <= 2 && abs($0.box.height - widest.height) <= 2 }
    } else {
        let before = shots.filter { $0.time < at && !$0.box.isNull }
        guard let last = before.last, let still = before.last(where: { atRest($0.time, draws) }) else { return nil }
        return (last, CGPoint(x: still.box.midX, y: still.box.midY))
    }
    guard let rest else { return nil }
    return (rest, CGPoint(x: rest.box.midX + (move?.dx ?? 0), y: rest.box.midY + (move?.dy ?? 0)))
}

// Self test, with the times and boxes of #708's failing run (switch 19 at 143.018, the move logged
// at 142.461, 54 pt up; the frame at 141.984 already moved; the last frame at 336.5): the push is
// 10 pt, as planned. The same run with the device ending 30 pt lower still fails PUSH. And when
// the last frame before the limit is a spin frame (narrower), the Nano at rest before it is used.
do {
    func shot(_ t: Double, _ midY: Double, w: Double = 388, h: Double = 518) -> Shot {
        var s = Shot(time: t, name: "self-test")
        s.box = CGRect(x: 503 - w / 2, y: midY - h / 2, width: w, height: h)
        return s
    }
    let move = (t: 142.461, dx: 0.0, dy: -54.5)
    let runs: [(String, [Shot])] = [
        ("#708", [shot(141.350, 381, w: 300, h: 500), shot(141.417, 381), shot(141.984, 327)]),
        ("spin last", [shot(140.900, 381), shot(141.300, 381, w: 120, h: 530), shot(141.440, 381, w: 330, h: 515),
                       shot(141.984, 327)]),
    ]
    for (name, shots) in runs {
        let center = restCenter(shots, at: 143.018, move: move, draws: [])?.1
        let push = 336.5 - (center?.y ?? 0), faulty = 366.5 - (center?.y ?? 0)
        guard (5...20).contains(push), !(5...20).contains(faulty) else {
            print(String(format: "FAIL the analyzer's self test (%@): push %.1f (5 to 20 wanted), a 30 pt fault gives %.1f",
                         name, push, faulty))
            exit(1)
        }
    }
}

// Self test, CLA-451: the frames and draws of run 52714848237 before switch 11. The center at rest is
// 503, so its two frames at 508 and 507 are good, and a device 12 pt out still fails CENTER (8 pt).
do {
    func shot(_ t: Double, _ midX: Double, _ w: Double) -> Shot {
        var s = Shot(time: t, name: "self-test")
        s.box = CGRect(x: midX - w / 2, y: 81, width: w, height: 518)
        return s
    }
    let shots = [shot(132.401, 503, 388), shot(133.234, 502, 382), shot(133.334, 498.5, 297), shot(134.367, 498.5, 297)]
    let draws = [(t: 132.991, angle: 0.0), (t: 133.228, angle: 12.3), (t: 133.328, angle: 44.5), (t: 134.337, angle: 63.0),
                 (t: 134.383, angle: 0.0)]
    let x = restCenter(shots, at: 134.411, move: nil, draws: draws)?.1.x ?? 0
    guard abs(508 - x) <= 8, abs(507 - x) <= 8, abs(515 - x) > 8, abs(491 - x) > 8 else {
        print(String(format: "FAIL the analyzer's self test (CLA-451): the center at rest is %.1f, 503 wanted", x))
        exit(1)
    }
}

let restFrames = Set(switches.flatMap { at in [shots.lastIndex { $0.time < at }, shots.lastIndex { $0.time < at && atRest($0.time, draws) }].compactMap { $0 } }
                     // Before a move: the frames in the 3 s before `moveSlack`, for the widest device.
                     + moves.flatMap { m in shots.indices.filter { shots[$0].time < m.t - moveSlack && shots[$0].time >= m.t - moveSlack - 3 } })
for i in shots.indices where near(shots[i].time) || restFrames.contains(i) {
    if let (n, box, shadow) = measure(framesDir.appendingPathComponent(shots[i].name)) {
        (shots[i].pixels, shots[i].box, shots[i].shadow) = (n, box, shadow)
    }
}
print("frames: \(shots.count), measured: \(shots.indices.filter { near(shots[$0].time) || restFrames.contains($0) }.count)")

// STALL (CTO 12-04): the app drew nothing for more than 250 ms while a turn ran (a draw on either
// side of the gap is turned). It does not fail the run, but each one is printed and counted,
// and SHADOW_JUMP does not compare two frames that lie on either side of it: they are that far
// apart in the turn. The pause between the two spins of a chain or double, at rest, is no stall.
var stalls: [(t0: Double, t1: Double)] = []
for (a, b) in zip(draws, draws.dropFirst()) where b.t - a.t > 0.25 && (abs(a.angle) > 0.05 || abs(b.angle) > 0.05) {
    guard let at = switches.last(where: { $0 <= b.t }), a.t <= at + 1.2 else { continue }
    stalls.append((a.t, b.t))
    print(String(format: "STALL switch %d: no frame drawn from +%.0f to +%.0f ms (%.0f ms)",
                 (switches.firstIndex(of: at) ?? 0) + 1, (a.t - at) * 1000, (b.t - at) * 1000, (b.t - a.t) * 1000))
}
print("stalls: \(stalls.count), hand-over waits capped at 50 ms: \(appLines.filter { $0.hasSuffix(" capped") }.count),"
      + " body-drawn timeouts: \(appLines.filter { $0.hasSuffix("body drawn timeout") }.count)")

var failures: [String] = []
var notes: [String] = []  // CLA-299: the known lines above, printed and not counted
// CLA-299: each switch's judged frames and its known line, counted after all switches (see below).
var shadowJudged: [(n: Int, judged: [(ms: Double, name: String, fail: [String], line: String, row: String)], known: Int?)] = []
var slowPairs = 0  // frame pairs SHADOW_JUMP could not judge (see below)
var csv = "switch,ms,frame,pixels,left,top,width,height,cx,cy,window_left,window_top,window_width,window_height,"
    + "shadow_pixels,shadow_per_column,shadow_width_ratio,shadow_strength,shadow_far,fail\n"
for (n, at) in switches.enumerated() {
    let move = moves.last { $0.t < at && $0.t > (n > 0 ? switches[n - 1] : 0) }
    // A switch must show: no captured frame after it means the input or the capture did nothing.
    let during = shots.filter { $0.time >= at && $0.time <= at + 1.2 }
    guard let found = restCenter(shots, at: at, move: move, draws: draws) else {
        failures.append("switch \(n + 1): no frame at rest before it")
        continue
    }
    let (rest, center) = found
    if during.isEmpty { failures.append("switch \(n + 1): no frame captured in the 1.2 s after it") }
    var strengthBefore: Double? = rest.shadow.strength, timeBefore = rest.time
    var widthBefore = rest.box.isNull ? 0 : Double(rest.box.width)
    // CLA-299: each frame's marks and line, judged for the known line once the switch is done.
    var judged: [(ms: Double, name: String, fail: [String], line: String, row: String)] = []
    // The "top" switch (Jason's recording 23:15 JST 12-04): macOS pushes the Classic's window down
    // (the menu bar), so the device ends lower than the Nano's center at rest: `final`, the last
    // frame of the switch. CTO 12-04: the first frame is at the center at rest, the center then
    // goes down to `final` with no step over 3 pt from one frame to the next (frames at most 70 ms
    // apart), and the push really came (PUSH: 5 to 20 pt; 10 planned).
    let top = kinds[n] == "top"
    let final = during.last { !$0.box.isNull && $0.box.height > 300 }.map { CGPoint(x: $0.box.midX, y: $0.box.midY) } ?? center
    if top {
        let push = final.y - center.y
        print(String(format: "switch %d (top): pushed %.1f pt down", n + 1, push))
        if push < 5 || push > 20 { failures.append(String(format: "switch %d (top): PUSH, the device ends %.1f pt below its center at rest", n + 1, push)) }
    }
    var centerBefore: (t: Double, y: Double)? = nil
    for shot in during {
        var fail: [String] = []
        var late = false  // CLA-299: a jump that a skipped part of the turn explains
        let box = shot.box
        if shot.pixels < 2000 || box.isNull { fail.append("EMPTY") }
        if !box.isNull && box.height > 300 {
            if !top && (abs(box.midX - center.x) > 8 || abs(box.midY - center.y) > 8) { fail.append("CENTER") }
            if top {
                let first = centerBefore == nil
                if abs(box.midX - center.x) > 8 || box.midY < min(center.y, final.y) - 8 || box.midY > max(center.y, final.y) + 8
                    || (first && abs(box.midY - center.y) > 3) {
                    fail.append("CENTER")
                }
                if let before = centerBefore, shot.time - before.t <= 0.07, abs(box.midY - before.y) > 3 { fail.append("STEP") }
                centerBefore = (shot.time, Double(box.midY))
            }
        }
        // The window at this time, in the capture's points.
        let win = windows.last { $0.t <= shot.time }
        var winBox = CGRect.null
        if let win { winBox = CGRect(x: win.x - area[0], y: win.y - area[1], width: win.w, height: win.h) }
        if !box.isNull && !winBox.isNull
            && (box.minX <= winBox.minX + 1 || box.minY <= winBox.minY + 1 || box.maxX >= winBox.maxX - 1 || box.maxY >= winBox.maxY - 1) {
            fail.append("EDGE")
        }
        let shadow = shot.shadow
        let perColumn = box.isNull ? 0 : Double(shadow.pixels) / box.width
        let ratio = box.isNull || shadow.box.isNull ? 0 : shadow.box.width / box.width
        if !box.isNull {
            if shadow.far > 64 { fail.append("SHADOW_FAR") }
            if perColumn < 60 { fail.append("SHADOW_MISSING") }
            if ratio < 1.05 { fail.append("SHADOW_NARROW") }
            let acrossStall = stalls.contains { timeBefore < $0.t1 && shot.time > $0.t0 }
            // CTO 12-04 (978d3a1, switch 12: 183 ms between two saved frames, across the real
            // Black-to-Silver fade): the capture was too slow to judge the pair when the frames
            // are more than 100 ms apart and the app drew frames over more than 100 ms between
            // them. Not when it drew nothing: the capture saves only changed frames, so a long
            // gap at rest (the frame at rest before a switch) is no missed frame.
            let drawnBetween = draws.filter { $0.t > timeBefore && $0.t < shot.time }
            let tooSlow = shot.time - timeBefore > 0.1 && (drawnBetween.last.map { $0.t } ?? 0) - (drawnBetween.first.map { $0.t } ?? 0) > 0.1
            if tooSlow && strengthBefore != nil { slowPairs += 1 }
            if let before = strengthBefore, !acrossStall, !tooSlow, abs(shadow.strength - before) > 0.03 {
                fail.append("SHADOW_JUMP")
                let width = Double(box.width)
                late = widthBefore > 0 && max(width, widthBefore) >= 2 * min(width, widthBefore) && abs(shadow.strength - before) <= 0.05
            }
            if shadow.strength > 1.6 * rest.shadow.strength { fail.append("SHADOW_DOUBLE") }
            strengthBefore = shadow.strength
            timeBefore = shot.time
            widthBefore = Double(box.width)
        }
        let ms = (shot.time - at) * 1000
        if fail == ["SHADOW_JUMP"] && late {
            notes.append(String(format: "switch %d at +%.0f ms (%@): late frame, SHADOW_JUMP after a skipped part of the turn",
                                n + 1, ms, shot.name))
            fail = []
        }
        var line = ""
        if !fail.isEmpty {
            line = (String(format: "switch %d at +%.0f ms (%@): %@ box %.0f,%.0f %.0fx%.0f, center at rest %.0f,%.0f,"
                                   + " shadow %.0f per column, %.2f wide, strength %.3f, %.0f pt out",
                                   n + 1, ms, shot.name, fail.joined(separator: "+"), box.minX, box.minY, box.width, box.height,
                                   center.x, center.y, perColumn, ratio, shadow.strength, shadow.far))
        }
        let row = String(format: "%d,%.1f,%@,%d,%.0f,%.0f,%.0f,%.0f,%.1f,%.1f,%.0f,%.0f,%.0f,%.0f,%d,%.1f,%.2f,%.3f,%.0f,%@\n",
                      n + 1, ms, shot.name, shot.pixels, box.isNull ? -1 : box.minX, box.isNull ? -1 : box.minY,
                      box.isNull ? 0 : box.width, box.isNull ? 0 : box.height, box.isNull ? -1 : box.midX, box.isNull ? -1 : box.midY,
                      winBox.isNull ? -1 : winBox.minX, winBox.isNull ? -1 : winBox.minY,
                      winBox.isNull ? 0 : winBox.width, winBox.isNull ? 0 : winBox.height,
                      shadow.pixels, perColumn, ratio, shadow.strength, shadow.far, fail.joined(separator: "+"))
        judged.append((ms, shot.name, fail, line, row))
    }
    // CLA-299: the known line, once per Body switch.
    let shadowMarks: Set<String> = ["SHADOW_MISSING", "SHADOW_NARROW", "SHADOW_DOUBLE", "SHADOW_JUMP"]
    var known: Int? = nil
    if kinds[n] == "body" || kinds[n] == "top",
       let k = judged.firstIndex(where: { !$0.fail.isEmpty }), k + 1 < judged.count,
       judged[k].fail.contains("SHADOW_MISSING"), Set(judged[k].fail).isSubset(of: shadowMarks),
       judged[k + 1].fail.allSatisfy({ $0 == "SHADOW_JUMP" }), judged[k + 1].ms <= 400 {
        known = k
        notes.append(String(format: "switch %d at +%.0f ms (%@): known line (CLA-299), %@, then %@ on the next frame",
                            n + 1, judged[k].ms, judged[k].name, judged[k].fail.joined(separator: "+"),
                            judged[k + 1].fail.isEmpty ? "nothing" : "SHADOW_JUMP"))
    }
    shadowJudged.append((n, judged, known))
}
// CLA-299 (CTO 03:03 JST 12-16): a switch's 1.2 s window can reach into the next switch. A frame
// pair that is a LATER switch's known line, and lies after that switch's start, is counted once
// (as that switch's NOTE), not again as a failure of the older switch. Only that exact pair: any
// other frame, and any other judging of those frames, is unchanged.
let knownLines: [(n: Int, at: Double, names: Set<String>)] = shadowJudged.compactMap { entry in
    guard let k = entry.known else { return nil }
    return (entry.n, switches[entry.n], [entry.judged[k].name, entry.judged[k + 1].name])
}
for (n, judged, known) in shadowJudged {
    for (i, frame) in judged.enumerated() {
        let own = known.map { i == $0 || i == $0 + 1 } ?? false
        // Only shadow marks may go: a CENTER, EDGE or EMPTY on that frame still fails here.
        let shadowOnly = Set(frame.fail).isSubset(of: ["SHADOW_MISSING", "SHADOW_NARROW", "SHADOW_DOUBLE", "SHADOW_JUMP"])
        let later = own || !shadowOnly ? nil : knownLines.first { line in
            line.n > n && line.names.contains(frame.name) && switches[n] + frame.ms / 1000 >= line.at
        }
        if let later, !frame.fail.isEmpty {
            print(String(format: "NOTE switch %d at +%.0f ms (%@): switch %d's known line (CLA-299), also inside switch %d's window, counted once",
                         n + 1, frame.ms, frame.name, later.n + 1, n + 1))
        }
        let noted = own || later != nil
        if !frame.fail.isEmpty && !noted { failures.append(frame.line) }
        csv += noted ? frame.row.replacingOccurrences(of: ",\(frame.fail.joined(separator: "+"))\n", with: ",NOTE_CLA299\n") : frame.row
    }
}
print("frame pairs too far apart for SHADOW_JUMP (over 100 ms, with frames drawn between): \(slowPairs)")
// Color turns (Jason's recording 13:10 JST 12-04: one frame in the new color as a spin starts,
// and one frame with no device after a second pick). For each "color", "chain" and "double"
// switch, the app logs each color spin it sets ("colorSpin from= to= middle= ends="). Each frame
// from the switch to 0.4 s after the last spin's end must show only the color due then: before
// the first spin's middle (90°) its old color, then each spin's new color after its middle. The
// color is read in two strips of the body beside the wheel (5 to 15 % in from each side, 55 to
// 85 % down the device's box). It fails on:
//   - COLOR: more than 25 % of the strips in a color of this switch that is not due. Frames more
//     than 15 % narrower than the device at rest and frames within 45 ms of a middle (40 ms plus one capture tick of slack, CTO 12-04) are not
//     judged: turned further, the strips reach the body's side, whose chrome and shade read as
//     Black or Silver (runs on #578: up to 0.36 at 0.59 to 0.77 of the width, none from 0.85).
//     A frame of the flat device in a wrong color is at full width;
//   - EMPTY: a frame with no device, also after the 1.2 s that the check above looks at;
//   - NO_SPIN: no color spin in the log for the switch.
// It writes one row per frame to <report>-colors.csv.
func word<S: StringProtocol>(_ line: S, _ key: String) -> String? {
    guard let range = line.range(of: " \(key)=") else { return nil }
    let value = line[range.upperBound...].prefix { $0 != " " }
    return value.isEmpty ? nil : String(value)
}
struct ColorSpin { let t: Double, from: String, to: String, middle: Double, ends: Double }
let colorSpins: [ColorSpin] = appLines.compactMap { raw in
    let line = " " + raw.dropFirst("FRAMETEST".count)
    guard line.contains(" colorSpin "), let t = time(line), let from = word(line, "from"), let to = word(line, "to"),
          let middle = numbers(line, "middle")?.first, let ends = numbers(line, "ends")?.first else { return nil }
    return ColorSpin(t: t, from: from, to: to, middle: middle, ends: ends)
}
let colorNames = ["Black", "Silver", "Pink", "Blue", "Green", "Red"]

/// The device color a pixel is: dark is Black, light grey is Silver, the rest by hue. Nil: none.
func colorName(_ r: Int, _ g: Int, _ b: Int) -> String? {
    let high = max(r, g, b), low = min(r, g, b)
    if high < 70 { return "Black" }
    let saturation = Double(high - low) / Double(high)
    if saturation < 0.15 { return high >= 140 ? "Silver" : nil }
    if saturation < 0.2 { return nil }
    let d = Double(high - low)
    var hue: Double
    if high == r { hue = 60 * (Double(g - b) / d) } else if high == g { hue = 60 * (Double(b - r) / d + 2) } else { hue = 60 * (Double(r - g) / d + 4) }
    if hue < 0 { hue += 360 }
    switch hue {
    case 100..<175: return "Green"
    case 175..<250: return "Blue"
    case 290..<335: return "Pink"
    case 335..., ..<20: return "Red"
    default: return nil
    }
}

/// A frame's device pixels, the device's box, and each color's part of the body strips.
func colorShot(_ url: URL) -> (pixels: Int, box: CGRect, parts: [String: Double])? {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        return nil
    }
    let w = image.width, h = image.height
    var bytes = [UInt8](repeating: 0, count: w * h * 4)
    let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
        guard let context = CGContext(
            data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return true
    }
    guard drawn else { return nil }
    func magenta(_ i: Int) -> Bool {
        let r = Int(bytes[i]), g = Int(bytes[i + 1]), b = Int(bytes[i + 2])
        return g < 24 && abs(r - b) < 30 && r > g + 50  // as `measure`: the background or the shadow on it
    }
    var rows = [Int](repeating: 0, count: h), cols = [Int](repeating: 0, count: w), total = 0
    for y in 0..<h {
        for x in 0..<w where !magenta((y * w + x) * 4) { rows[y] += 1; cols[x] += 1; total += 1 }
    }
    guard let top = rows.firstIndex(where: { $0 > 3 }), let bottom = rows.lastIndex(where: { $0 > 3 }),
          let left = cols.firstIndex(where: { $0 > 3 }), let right = cols.lastIndex(where: { $0 > 3 })
    else { return (total, .null, [:]) }
    let box = CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)
    var counts: [String: Int] = [:], strip = 0
    let y0 = top + Int(0.55 * box.height), y1 = top + Int(0.85 * box.height)
    let x0 = Int(0.05 * box.width), x1 = Int(0.15 * box.width)
    for y in y0..<max(y0, y1) {
        for x in Array(left + x0..<left + x1) + Array(right - x1..<right - x0) where x >= 0 && x < w {
            let i = (y * w + x) * 4
            if magenta(i) { continue }
            strip += 1
            if let name = colorName(Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2])) { counts[name, default: 0] += 1 }
        }
    }
    return (total, box, strip == 0 ? [:] : counts.mapValues { Double($0) / Double(strip) })
}

var colorCSV = "switch,kind,ms,frame,due,width_ratio," + colorNames.joined(separator: ",") + ",fail\n"
for (n, at) in switches.enumerated() where ["color", "chain", "double"].contains(kinds[n]) {
    let end = n + 1 < switches.count ? switches[n + 1] : Double.infinity
    let spins = colorSpins.filter { $0.t >= at - 0.05 && $0.t < end }.sorted { $0.t < $1.t }
    guard let first = spins.first, let last = spins.last else {
        failures.append("switch \(n + 1) (\(kinds[n])): NO_SPIN, no color spin in the app's log")
        continue
    }
    let involved = Set(spins.flatMap { [$0.from, $0.to] })
    guard let restShot = shots.last(where: { $0.time < at && atRest($0.time, draws) }), let rest = colorShot(framesDir.appendingPathComponent(restShot.name)),
          !rest.box.isNull else {
        failures.append("switch \(n + 1) (\(kinds[n])): no frame at rest before it")
        continue
    }
    for shot in shots where shot.time >= at && shot.time <= min(end, last.ends + 0.4) {
        guard let frame = colorShot(framesDir.appendingPathComponent(shot.name)) else { continue }
        let due = spins.last { $0.middle <= shot.time }?.to ?? first.from
        let ratio = frame.box.isNull ? 0 : frame.box.width / rest.box.width
        var fail: [String] = []
        if frame.pixels < 2000 || frame.box.isNull { fail.append("EMPTY") }
        let judged = ratio >= 0.85 && !spins.contains { abs($0.middle - shot.time) < 0.045 }
        let wrong = involved.subtracting([due]).filter { (frame.parts[$0] ?? 0) > 0.25 }.sorted()
        if judged && !wrong.isEmpty { fail.append("COLOR") }
        let ms = (shot.time - at) * 1000
        if !fail.isEmpty {
            failures.append(String(format: "switch %d (%@) at +%.0f ms (%@): %@, %@ due, %@", n + 1, kinds[n], ms, shot.name,
                                   fail.joined(separator: "+"), due,
                                   colorNames.map { String(format: "%@ %.2f", $0, frame.parts[$0] ?? 0) }.joined(separator: " ")))
        }
        colorCSV += String(format: "%d,%@,%.1f,%@,%@,%.2f,", n + 1, kinds[n], ms, shot.name, due, ratio)
            + colorNames.map { String(format: "%.3f", frame.parts[$0] ?? 0) }.joined(separator: ",") + ",\(fail.joined(separator: "+"))\n"
    }
}
try colorCSV.write(toFile: arguments[4].replacingOccurrences(of: ".csv", with: "") + "-colors.csv", atomically: true, encoding: .utf8)
print("color switches: \(kinds.filter { ["color", "chain", "double"].contains($0) }.count), color spins in the log: \(colorSpins.count)")
// The same color switches, from the app's own log, at any frame rate (CTO 12-04: the capture,
// 15 to 30 fps, did not see the faults with the fix turned off). The app logs:
//   - "pocket color=X": the color the window's 2D device draws (`PocketSkin`), at each change;
//   - "handover shown=S": the 2D device's opacity, at each change (`K3DHandover`);
//   - "metal visible=B": the Metal view at full opacity (true) or at 0.001 (false), at each change.
// A logged change is a SwiftUI update, not always a frame on screen, so these checks can only
// be too strict. For each color switch, from the switch to 0.4 s after the last spin's end:
//   - LOG_COLOR: the 2D device changes to a color that is not due then (as COLOR: the old color
//     to the first spin's middle, then each spin's new color), with 40 ms for the frame's lead;
//   - LOG_EMPTY: the 2D device drops below opacity 1 while the Metal view was not at full
//     opacity at least 5 ms before (an earlier update): its layer comes one frame late, so that
//     frame shows only the shadow.
struct LogLine { let t: Double, key: String, value: String }
let logLines: [LogLine] = appLines.compactMap { raw in
    let line = " " + raw.dropFirst("FRAMETEST".count)
    guard let t = time(line) else { return nil }
    for (marker, key) in [(" pocket ", "color"), (" handover ", "shown"), (" metal ", "visible")] where line.contains(marker) {
        if let value = word(line, key) { return LogLine(t: t, key: key, value: value) }
    }
    return nil
}
for (n, at) in switches.enumerated() where ["color", "chain", "double"].contains(kinds[n]) {
    let end = n + 1 < switches.count ? switches[n + 1] : Double.infinity
    let spins = colorSpins.filter { $0.t >= at - 0.05 && $0.t < end }.sorted { $0.t < $1.t }
    guard let first = spins.first, let last = spins.last else { continue }  // NO_SPIN above
    func due(_ t: Double) -> String { spins.last { $0.middle <= t }?.to ?? first.from }
    let stop = min(end, last.ends + 0.4)
    var shownBefore = 1.0
    for (i, line) in logLines.enumerated() where line.t >= at && line.t <= stop {
        let ms = (line.t - at) * 1000
        switch line.key {
        case "color":
            if line.value != due(line.t) && line.value != due(line.t + 0.04) {
                failures.append(String(format: "switch %d (%@) at +%.0f ms: LOG_COLOR, the 2D device draws %@, %@ due",
                                       n + 1, kinds[n], ms, line.value, due(line.t)))
            }
        case "shown":
            let shown = Double(line.value) ?? 1
            if shown < 1 && shownBefore >= 1 {
                let metal = logLines[..<i].last { $0.key == "visible" }
                if metal?.value != "true" || line.t - (metal?.t ?? 0) < 0.005 {
                    failures.append(String(format: "switch %d (%@) at +%.0f ms: LOG_EMPTY, the 2D device at %.3f, the Metal view %@",
                                           n + 1, kinds[n], ms, shown,
                                           metal.map { $0.value == "true" ? String(format: "at full opacity only %.0f ms before", (line.t - $0.t) * 1000) : "at 0.001" } ?? "never shown"))
                }
            }
            shownBefore = shown
        default: break
        }
    }
}
print("log lines: \(logLines.filter { $0.key == "color" }.count) colors, \(logLines.filter { $0.key == "shown" }.count) opacities, \(logLines.filter { $0.key == "visible" }.count) Metal changes")
// BODY_NEW_EARLY (Designer 2 on #577 af3d0c0: the new Nano showed flat over the turning Classic
// for up to 125 ms, two bodies and two shadows, and the checks above passed): in a Body switch,
// from the switch to the middle (the first draw of the other body in the log), a frame must not
// show the new body at rest. A frame fails when more than 60 % of the device pixels of the frame
// at rest after the switch are the same there (within 4 per channel). Good frames on af3d0c0:
// at most 0.30 (the bodies' shared silver); the faulty ones 0.92 to 0.99.
func rgb(_ url: URL) -> (w: Int, h: Int, bytes: [UInt8])? {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        return nil
    }
    let w = image.width, h = image.height
    var bytes = [UInt8](repeating: 0, count: w * h * 4)
    let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
        guard let context = CGContext(
            data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return true
    }
    return drawn ? (w, h, bytes) : nil
}
var bodyChecked = 0
for (n, at) in switches.enumerated() where ["body", "top"].contains(kinds[n]) {
    let next = n + 1 < switches.count ? switches[n + 1] : .infinity
    let drawsAfter: [(t: Double, body: String)] = appLines.compactMap { raw in
        guard raw.contains(" draw "), raw.contains(" drew=true ") else { return nil }
        let line = " " + raw.dropFirst("FRAMETEST".count)
        guard let t = time(line), t > at, t < next, let body = word(line, "body") else { return nil }
        return (t, body)
    }
    guard let first = drawsAfter.first, let middle = drawsAfter.first(where: { $0.body != first.body })?.t,
          let after = shots.last(where: { $0.time > middle && $0.time < next - 0.05 }),
          let new = rgb(framesDir.appendingPathComponent(after.name))
    else {
        failures.append("switch \(n + 1) (body): no middle in the log or no frame at rest after it")
        continue
    }
    var device: [Int] = []
    for i in stride(from: 0, to: new.bytes.count, by: 4) {
        let r = Int(new.bytes[i]), g = Int(new.bytes[i + 1]), b = Int(new.bytes[i + 2])
        if !(g < 24 && abs(r - b) < 30 && r > g + 50) { device.append(i) }
    }
    guard !device.isEmpty else { continue }
    for shot in shots where shot.time >= at && shot.time < middle {
        guard let frame = rgb(framesDir.appendingPathComponent(shot.name)), frame.w == new.w, frame.h == new.h else { continue }
        bodyChecked += 1
        let same = device.filter { i in (0..<3).allSatisfy { abs(Int(frame.bytes[i + $0]) - Int(new.bytes[i + $0])) <= 4 } }.count
        let share = Double(same) / Double(device.count)
        if share > 0.6 {
            failures.append(String(format: "switch %d at +%.0f ms (%@): BODY_NEW_EARLY, %.0f %% of the new body at rest (%@) before the middle (+%.0f ms)",
                                   n + 1, (shot.time - at) * 1000, shot.name, share * 100, after.name, (middle - at) * 1000))
        }
    }
    // STANDIN (Jason's recording 23:15 JST 12-04: the Pink Nano's old picture read "Color
    // Black"): the old body's picture is made from a state whose Color setting is the color the
    // device showed. From the app's log ("bodySpin oldPicture color=X shown=Y"): pixels cannot
    // tell, the stand-in differs from the 2D device by 3400 to 6000 pixels anyway (resampling).
    if let line = appLines.first(where: { $0.contains(" bodySpin oldPicture ") && (time(" " + $0.dropFirst("FRAMETEST".count)) ?? 0) > at }),
       let color = word(" " + line.dropFirst("FRAMETEST".count), "color"), let shown = word(" " + line.dropFirst("FRAMETEST".count), "shown"),
       color != shown {
        failures.append("switch \(n + 1) (\(kinds[n])): STANDIN, the old body's picture says Color \(color), the device showed \(shown)")
    }
}
print("body switches: frames before the middle checked for the new body: \(bodyChecked)")
// TURN_LATE (Jason's recording 23:15 JST 12-04: Body pressed again just after a spin ended, and
// the first 3D frame was near edge-on, so the first half of the turn never showed): in a Body
// switch, the first 3D frame drawn turned must be within 20 degrees of the start (Codex: the
// second half's angles are negative, -90 to 0, so a start past 90 degrees fails too).
for (n, at) in switches.enumerated() where ["body", "top"].contains(kinds[n]) {
    let next = n + 1 < switches.count ? switches[n + 1] : .infinity
    let first = appLines.lazy.compactMap { raw -> (t: Double, angle: Double)? in
        guard raw.contains(" draw "), raw.contains(" drew=true "), raw.contains(" hidden=false") else { return nil }
        let line = " " + raw.dropFirst("FRAMETEST".count)
        guard let t = time(line), t > at, t < next, let angle = numbers(line, "angle")?.first, abs(angle) > 0.05 else { return nil }
        return (t, abs(angle))
    }.first
    if let first, first.angle >= 20 {
        failures.append(String(format: "switch %d (body) at +%.0f ms: TURN_LATE, the first turned 3D frame is at %.1f degrees",
                               n + 1, (first.t - at) * 1000, first.angle))
    }
}
try csv.write(toFile: arguments[4], atomically: true, encoding: .utf8)
for failure in failures { print("FAIL \(failure)") }
for note in notes { print("NOTE \(note)") }
// On a failure: the frames it names (two per switch) and the frame at rest before the switch, at
// a quarter of their size as JPEG in base64 ("IMAGE <name> <w>x<h> <data>"), for readers who
// cannot download the artifact.
if !failures.isEmpty {
    var dump: [String] = []
    for (n, at) in switches.enumerated() where failures.contains(where: { $0.hasPrefix("switch \(n + 1) ") }) {
        if let rest = shots.last(where: { $0.time < at }) { dump.append(rest.name) }
        let named = shots.filter { s in failures.contains { $0.hasPrefix("switch \(n + 1) ") && $0.contains(s.name) } }
        dump += named.prefix(2).map(\.name)
    }
    for name in Array(NSOrderedSet(array: dump)).compactMap({ $0 as? String }).prefix(12) {
        guard let source = CGImageSourceCreateWithURL(framesDir.appendingPathComponent(name) as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { continue }
        let w = image.width / 4, h = image.height / 4
        guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { continue }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let data = NSMutableData()
        guard let small = context.makeImage(), let out = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else { continue }
        CGImageDestinationAddImage(out, small, [kCGImageDestinationLossyCompressionQuality: 0.7] as CFDictionary)
        guard CGImageDestinationFinalize(out) else { continue }
        print("IMAGE \(name) \(w)x\(h) \((data as Data).base64EncodedString())")
    }
}
print(failures.isEmpty ? "PASS: \(switches.count) switches, no empty frame, no center jump, no cut, the shadow round the body in every frame" : "\(failures.count) failures")
print("\(failures.count) failures, \(notes.count) notes")
exit(failures.isEmpty ? 0 : 1)
