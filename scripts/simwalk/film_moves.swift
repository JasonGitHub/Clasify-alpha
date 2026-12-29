// Reads a film (`simctl io recordVideo`) of `-SimWalkMoves run` and checks it (moves_check.swift).
// Usage: film_moves <film.mov> gate|report <list changes of the fast turns in Dark> <and in Light> <file for the numbers of frames to save>. AVFoundation only. It prints numbers, never pictures;
// save_frames.swift saves the first faulty frames of each part.
import AVFoundation
import Foundation

/// Places in the film of the newest Pro Max, 1320 x 2868 pixels, 3 a point.
enum Place {
    static let size = (1320, 2868)
    static let strip = (x: 228 + 18, y: 228, cell: 36, cells: 24)  // SimWalkMoves.mark
    static let cover = (x: 670..<1236, y: 900..<1370)  // under the gloss
    static let rows = (x: 80, y: 353, width: 448, height: 1037.0 / 6, cell: 8)
    static let screen = (x: 80..<1238, y: 360..<1384, cell: 32)
}

func shot(_ base: UnsafeMutablePointer<UInt8>, _ bytes: Int, _ t: Double, _ n: Int) -> Shot {
    func grey(_ x: Int, _ y: Int) -> Int { let p = base + y * bytes + x * 4; return (Int(p[2]) * 77 + Int(p[1]) * 151 + Int(p[0]) * 28) >> 8 }
    // The strip. A broken pattern is part 0, which no check reads.
    let on = (0..<Place.strip.cells).map { grey(Place.strip.x + $0 * Place.strip.cell, Place.strip.y) > 128 ? 1 : 0 }
    let bits = on[1...20], good = on[0] == 1 && on[21] == bits.reduce(0, +) % 2 && on[22] == 0 && on[23] == 1
    func number(_ r: Range<Int>) -> Int { on[r].reduce(0) { $0 * 2 + $1 } }
    // The cover: the mean color and the brightest column.
    var sum = [0, 0, 0], columns: [Double] = [], samples = 0
    for x in stride(from: Place.cover.x.lowerBound, to: Place.cover.x.upperBound, by: 4) {
        var column = 0, m = 0
        for y in stride(from: Place.cover.y.lowerBound, to: Place.cover.y.upperBound, by: 10) {
            let p = base + y * bytes + x * 4
            sum[0] += Int(p[2]); sum[1] += Int(p[1]); sum[2] += Int(p[0])
            column += grey(x, y); m += 1
        }
        columns.append(Double(column) / Double(m)); samples += m
    }
    let mean = columns.reduce(0, +) / Double(columns.count)
    var line: Double?
    if let top = columns.max(), top > mean + 25 {  // the middle of the columns near the brightest
        let near = columns.indices.filter { columns[$0] > mean + (top - mean) * 0.6 }
        line = Double(Place.cover.x.lowerBound + 4 * near.reduce(0, +) / near.count)
    }
    func cell(_ x: Int, _ y: Int, _ side: Int) -> UInt8 {
        var s = 0, m = 0
        for dy in stride(from: side / 8, to: side, by: max(2, side / 8)) { for dx in stride(from: side / 8, to: side, by: max(2, side / 8)) { s += grey(x + dx, y + dy); m += 1 } }
        return UInt8(s / m)
    }
    let side = Place.rows.cell
    let rows = (0..<6).map { r in
        let top = Place.rows.y + Int((Double(r) * Place.rows.height).rounded())
        return stride(from: 0, to: Int(Place.rows.height) - side, by: side).flatMap { y in
            stride(from: 0, to: Place.rows.width, by: side).map { x in cell(Place.rows.x + x, top + y, side) }
        }
    }
    let screen = stride(from: Place.screen.y.lowerBound, to: Place.screen.y.upperBound - 31, by: 32).flatMap { y in
        stride(from: Place.screen.x.lowerBound, to: Place.screen.x.upperBound - 31, by: 32).map { x in cell(x, y, 32) }
    }
    return Shot(n: n, t: t, part: good ? number(1..<5) : 0, sel: number(5..<13), off: number(13..<21),
                cover: sum.map { Double($0) / Double(samples) }, line: line, rows: rows, screen: screen)
}

@main struct FilmMoves {
    static func stop(_ why: String) -> Never { print("moving screen: RED, not checked (\(why))"); exit(1) }

    static func main() async throws {
        let arguments = CommandLine.arguments
        guard arguments.count == 6, let dark = Int(arguments[3]), let light = Int(arguments[4]) else { stop("usage: film_moves <film.mov> gate|report <dark> <light> <file>") }
        let asset = AVURLAsset(url: URL(fileURLWithPath: arguments[1]))
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { stop("no video track") }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ])
        reader.add(output)
        guard reader.startReading() else { stop("cannot read: \(String(describing: reader.error))") }
        var shots: [Shot] = [], size = (0, 0), unmarked = 0, count = 0
        let began = Date()
        while let sample = output.copyNextSampleBuffer() {
            guard let image = CMSampleBufferGetImageBuffer(sample) else { continue }
            CVPixelBufferLockBaseAddress(image, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
            guard let base = CVPixelBufferGetBaseAddress(image)?.assumingMemoryBound(to: UInt8.self) else { continue }
            size = (CVPixelBufferGetWidth(image), CVPixelBufferGetHeight(image))
            guard size == Place.size else { stop("the film is \(size.0) x \(size.1), not 1320 x 2868") }
            let one = shot(base, CVPixelBufferGetBytesPerRow(image), CMSampleBufferGetPresentationTimeStamp(sample).seconds, count)
            count += 1
            if one.part == 0 { unmarked += 1 } else { shots.append(one) }
        }
        guard reader.status == .completed else { stop("the read ended early: \(String(describing: reader.error))") }
        print("moving screen: \(shots.count) marked frames and \(unmarked) others, read in \(Int(Date().timeIntervalSince(began))) s")
        let (lines, frames, code) = checkAll(shots, moved: (dark, light), gate: arguments[2] == "gate")
        print(lines.joined(separator: "\n"))
        try (frames.joined(separator: "\n") + "\n").write(toFile: arguments[5], atomically: true, encoding: .utf8)
        exit(code)
    }
}
