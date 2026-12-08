// The first-start frame test (Jason's recording on launch build 615: the device gone for one
// frame at the arrival's end). It checks the frames of a first start, captured from the launch.
// Usage: arrival <frames dir> <app stdout>
// It fails on:
//   - EMPTY: once the device has shown, a frame with no device (fewer than 2000 non-magenta
//     pixels), in the frames up to the capture's end;
//   - HIDDEN: an app log line where the 2D device is hidden although it is due
//     (`handover shown=0.000 flat=1.000`): the same fault, even if the capture missed its frame;
//   - NO_ARRIVAL: no frame with the device, or no handover line in the log (the arrival did not run).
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
let handovers = appLines.filter { $0.contains(" handover shown=") }
if handovers.isEmpty { failures += 1; print("FAIL NO_ARRIVAL: no handover line in the app log") }
for line in handovers where line.contains(" shown=0.000 flat=1.000") {
    failures += 1
    print("FAIL HIDDEN \(line)")
}
print("\(names.count) frames, \(handovers.count) handover lines, \(failures) failures")
exit(failures == 0 ? 0 : 1)
