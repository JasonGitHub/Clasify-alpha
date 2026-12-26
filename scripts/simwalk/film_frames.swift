// Reads a film (`simctl io recordVideo`) and writes each frame small, as raw RGB, to stdout for
// darkstart.py: a line "F <seconds> <width> <height>", then width * height * 3 bytes.
// Usage: film_frames <film.mov>. AVFoundation only; one pixel of each 16 x 16 is kept.
import AVFoundation
import Foundation

func stop(_ why: String) -> Never {
    FileHandle.standardError.write(Data("film_frames: \(why)\n".utf8))
    exit(1)
}

guard CommandLine.arguments.count == 2 else { stop("usage: film_frames <film.mov>") }
let asset = AVURLAsset(url: URL(fileURLWithPath: CommandLine.arguments[1]))
guard let track = try await asset.loadTracks(withMediaType: .video).first else { stop("no video track") }
let reader = try AVAssetReader(asset: asset)
let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
])
reader.add(output)
guard reader.startReading() else { stop("cannot read: \(String(describing: reader.error))") }

let step = 16
while let sample = output.copyNextSampleBuffer() {
    guard let image = CMSampleBufferGetImageBuffer(sample) else { continue }
    let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
    CVPixelBufferLockBaseAddress(image, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
    guard let base = CVPixelBufferGetBaseAddress(image)?.assumingMemoryBound(to: UInt8.self) else { continue }
    let row = CVPixelBufferGetBytesPerRow(image)
    let xs = Array(stride(from: step / 2, to: CVPixelBufferGetWidth(image), by: step))
    let ys = Array(stride(from: step / 2, to: CVPixelBufferGetHeight(image), by: step))
    var bytes = Data(capacity: xs.count * ys.count * 3)
    for y in ys {
        for x in xs {
            let p = base + y * row + x * 4
            bytes.append(contentsOf: [p[2], p[1], p[0]])
        }
    }
    FileHandle.standardOutput.write(Data("F \(time) \(xs.count) \(ys.count)\n".utf8) + bytes)
}
guard reader.status == .completed else { stop("the read ended early: \(String(describing: reader.error))") }
