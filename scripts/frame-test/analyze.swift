// CLA-196 (the window frame test): checks the captured frames of each Body switch.
// Usage: analyze <frames dir> <app stdout> <capture stdout> <report.csv>
// For each switch (a "switch n" line in the app's log), it looks at the frames from the switch to
// 1.2 s after it, and fails on:
//   - EMPTY: a frame with no device (fewer than 2000 non-magenta pixels);
//   - CENTER: on a frame where the device is more than 300 pt tall, its center more than 8 pt
//     from the center at rest just before the switch (the window keeps the device's center);
//   - EDGE: the device's box within 1 pt of the device window's edge (the window cuts it).
// And on the shadow (Jason 12:38 JST 12-04: "check shadow when we do a new spin"): the magenta
// pixels darkened by more than 3 %. Limits from the good run on main 545879a (CTO 12-04):
//   - SHADOW_FAR: a shadow pixel more than 64 pt from the device's box (good: 35 to 48), so no
//     window-shaped strip and no leftover of the old body;
//   - SHADOW_MISSING: fewer than 60 shadow pixels per column of the device (good: 94 to 409);
//   - SHADOW_NARROW: the shadow less than 1.05 times as wide as the device (good: 1.11 to 1.69),
//     so a shadow as wide as the body, with nothing outside it, fails by itself;
//   - SHADOW_JUMP: the shadow's mean strength changes by more than 0.03 from the frame before
//     (good: at most 0.017), from the frame at rest before the switch on;
//   - SHADOW_DOUBLE: the shadow's mean strength more than 1.6 times the one at rest before the
//     switch: two shadows on top of each other (the 2D device's and the 3D body's).
// It writes one CSV row per frame and prints each failure. Exit 1 on any failure.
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
print("switches: \(switches.count), window frames in the log: \(windows.count)")
// The app runs 5 Body switches and 3 color turns, then logs "done". Less means it stopped, and
// the missing switches were never checked.
let expected = 8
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
let restFrames = Set(switches.compactMap { at in shots.lastIndex { $0.time < at } })
for i in shots.indices where near(shots[i].time) || restFrames.contains(i) {
    if let (n, box, shadow) = measure(framesDir.appendingPathComponent(shots[i].name)) {
        (shots[i].pixels, shots[i].box, shots[i].shadow) = (n, box, shadow)
    }
}
print("frames: \(shots.count), measured: \(shots.indices.filter { near(shots[$0].time) || restFrames.contains($0) }.count)")

var failures: [String] = []
var csv = "switch,ms,frame,pixels,left,top,width,height,cx,cy,window_left,window_top,window_width,window_height,"
    + "shadow_pixels,shadow_per_column,shadow_width_ratio,shadow_strength,shadow_far,fail\n"
for (n, at) in switches.enumerated() {
    let rest = shots.last { $0.time < at && !$0.box.isNull }
    guard let center = rest.map({ CGPoint(x: $0.box.midX, y: $0.box.midY) }) else {
        failures.append("switch \(n + 1): no frame at rest before it")
        continue
    }
    // A switch must show: no captured frame after it means the input or the capture did nothing.
    let during = shots.filter { $0.time >= at && $0.time <= at + 1.2 }
    if during.isEmpty { failures.append("switch \(n + 1): no frame captured in the 1.2 s after it") }
    var strengthBefore = rest?.shadow.strength
    for shot in during {
        var fail: [String] = []
        let box = shot.box
        if shot.pixels < 2000 || box.isNull { fail.append("EMPTY") }
        if !box.isNull && box.height > 300 && (abs(box.midX - center.x) > 8 || abs(box.midY - center.y) > 8) { fail.append("CENTER") }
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
            if let before = strengthBefore, abs(shadow.strength - before) > 0.03 { fail.append("SHADOW_JUMP") }
            if let atRest = rest?.shadow.strength, shadow.strength > 1.6 * atRest { fail.append("SHADOW_DOUBLE") }
            strengthBefore = shadow.strength
        }
        let ms = (shot.time - at) * 1000
        if !fail.isEmpty {
            failures.append(String(format: "switch %d at +%.0f ms (%@): %@ box %.0f,%.0f %.0fx%.0f, center at rest %.0f,%.0f,"
                                   + " shadow %.0f per column, %.2f wide, strength %.3f, %.0f pt out",
                                   n + 1, ms, shot.name, fail.joined(separator: "+"), box.minX, box.minY, box.width, box.height,
                                   center.x, center.y, perColumn, ratio, shadow.strength, shadow.far))
        }
        csv += String(format: "%d,%.1f,%@,%d,%.0f,%.0f,%.0f,%.0f,%.1f,%.1f,%.0f,%.0f,%.0f,%.0f,%d,%.1f,%.2f,%.3f,%.0f,%@\n",
                      n + 1, ms, shot.name, shot.pixels, box.isNull ? -1 : box.minX, box.isNull ? -1 : box.minY,
                      box.isNull ? 0 : box.width, box.isNull ? 0 : box.height, box.isNull ? -1 : box.midX, box.isNull ? -1 : box.midY,
                      winBox.isNull ? -1 : winBox.minX, winBox.isNull ? -1 : winBox.minY,
                      winBox.isNull ? 0 : winBox.width, winBox.isNull ? 0 : winBox.height,
                      shadow.pixels, perColumn, ratio, shadow.strength, shadow.far, fail.joined(separator: "+"))
    }
}
try csv.write(toFile: arguments[4], atomically: true, encoding: .utf8)
for failure in failures { print("FAIL \(failure)") }
print(failures.isEmpty ? "PASS: \(switches.count) switches, no empty frame, no center jump, no cut, the shadow round the body in every frame" : "\(failures.count) failures")
exit(failures.isEmpty ? 0 : 1)
