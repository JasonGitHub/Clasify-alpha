// The first-start frame test (Jason's recording on launch build 615: the device gone for one
// frame at the arrival's end). It checks the frames of a first start, captured from the launch.
// Usage: arrival <frames dir> <app stdout>
// It fails on:
//   - EMPTY: once the device has shown, a frame with no device (fewer than 2000 non-magenta
//     pixels), in the frames up to the capture's end;
//   - HIDDEN: an app log line where the 2D device is hidden although it is due
//     (`handover shown=0.000 flat=1.000`): the same fault, even if the capture missed its frame;
//   - NO_ARRIVAL: no frame with the device, no handover line in the log (the arrival did not
//     run), or a capture that does not cover the arrival's end (Codex on #631): its first frame
//     must come at least 0.5 s before the last handover line, its last frame 0.5 s after it.
//     The frames' names and the log share one clock (`CACurrentMediaTime`).
// It prints one line per frame and each failure. Exit 1 on any failure.
import CoreGraphics
import Foundation
import ImageIO

let arguments = CommandLine.arguments
guard arguments.count == 3 else {
    print("usage: arrival <frames dir> <app stdout>")
    exit(1)
}
let framesDir = URL(fileURLWithPath: arguments[1], isDirectory: true)
let appLines = (try? String(contentsOfFile: arguments[2], encoding: .utf8))?.split(separator: "\n").filter { $0.hasPrefix("FRAMETEST") } ?? []

/// The frame's pixels that are not magenta (the background, and the shadow on it).
func devicePixels(_ url: URL) -> Int? {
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
    var total = 0
    for i in stride(from: 0, to: bytes.count, by: 4) {
        let r = Int(bytes[i]), g = Int(bytes[i + 1]), b = Int(bytes[i + 2])
        if !(g < 24 && abs(r - b) < 30 && r > g + 50) { total += 1 }  // as `analyze`: not the background
    }
    return total
}

var failures = 0
let names = ((try? FileManager.default.contentsOfDirectory(atPath: framesDir.path)) ?? []).filter { $0.hasSuffix(".png") }.sorted()
var shown = false
for name in names {
    guard let pixels = devicePixels(framesDir.appendingPathComponent(name)) else { continue }
    let empty = pixels < 2000
    if !empty { shown = true }
    let fail = shown && empty
    print("\(name) pixels=\(pixels)\(fail ? " EMPTY" : "")")
    if fail { failures += 1; print("FAIL EMPTY \(name)") }
}
if !shown { failures += 1; print("FAIL NO_ARRIVAL: no frame shows the device (\(names.count) frames)") }
/// A log line's time, from `t=`.
func lineTime<S: StringProtocol>(_ line: S) -> Double? {
    guard let range = line.range(of: " t=") else { return nil }
    return Double(line[range.upperBound...].prefix { $0 != " " })
}
// The arrival's handover lines: those before the test's first Body switch (at 5 s), if it came.
let firstSwitch = appLines.first { $0.contains(" switch ") }.flatMap(lineTime) ?? .infinity
let handovers = appLines.filter { $0.contains(" handover shown=") && (lineTime($0) ?? 0) < firstSwitch }
if handovers.isEmpty { failures += 1; print("FAIL NO_ARRIVAL: no handover line in the app log") }
/// A frame's time, from its name `f<n>_<time>.png`.
func frameTime(_ name: String) -> Double? { name.split(separator: "_").last.flatMap { Double($0.dropLast(4)) } }
// The arrival ends with the last handover change (the 2D device at rest): the capture must cover it.
if let end = handovers.last.flatMap(lineTime), let first = names.first.flatMap(frameTime), let last = names.last.flatMap(frameTime) {
    print(String(format: "arrival end t=%.4f, frames %.4f to %.4f", end, first, last))
    if first > end - 0.5 || last < end + 0.5 {
        failures += 1
        print("FAIL NO_ARRIVAL: the capture does not cover the arrival's end")
    }
} else if !handovers.isEmpty {
    failures += 1
    print("FAIL NO_ARRIVAL: no times to check the capture against the arrival's end")
}
for line in handovers where line.contains(" shown=0.000 flat=1.000") {
    failures += 1
    print("FAIL HIDDEN \(line)")
}
print("\(names.count) frames, \(handovers.count) handover lines, \(failures) failures")
exit(failures == 0 ? 0 : 1)
