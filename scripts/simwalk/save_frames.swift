// Saves single frames of a film as PNG at full size, for a red dark start check (darkstart.sh).
// Usage: save_frames <film.mov> <folder>, with a line "<frame number> <name>" for each on stdin
// (darkstart.py writes them). Frames count from 0, as film_frames.swift writes them.
import AVFoundation
import CoreImage
import Foundation

func stop(_ why: String) -> Never {
    FileHandle.standardError.write(Data("save_frames: \(why)\n".utf8))
    exit(1)
}

guard CommandLine.arguments.count == 3 else { stop("usage: save_frames <film.mov> <folder>") }
let folder = URL(fileURLWithPath: CommandLine.arguments[2])
var names: [Int: String] = [:]
while let line = readLine() {
    let parts = line.split(separator: " ")
    if parts.count == 2, let number = Int(parts[0]) { names[number] = String(parts[1]) }
}
let asset = AVURLAsset(url: URL(fileURLWithPath: CommandLine.arguments[1]))
guard let track = try await asset.loadTracks(withMediaType: .video).first else { stop("no video track") }
let reader = try AVAssetReader(asset: asset)
let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
])
reader.add(output)
guard reader.startReading() else { stop("cannot read: \(String(describing: reader.error))") }
guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { stop("no color space") }

let context = CIContext()
var number = 0
while !names.isEmpty, let sample = output.copyNextSampleBuffer() {
    guard let image = CMSampleBufferGetImageBuffer(sample) else { continue }
    if let name = names.removeValue(forKey: number) {
        try context.writePNGRepresentation(of: CIImage(cvPixelBuffer: image), to: folder.appendingPathComponent("\(name).png"),
                                           format: .RGBA8, colorSpace: space)
    }
    number += 1
}
guard names.isEmpty else { stop("the film has \(number) frames only") }
