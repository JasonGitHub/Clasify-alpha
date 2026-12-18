import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Wheel band (Jason "Nice build it" 14:34 JST 12-18, Designer 2's wheel-band-build-spec.md):
/// pictures for Designer 2's MATCH, the Pro Max's 308 point wheel turning with the finger near
/// the rim (shade at .42), at mid ring (.35) and near the center button (.30), in Black, Silver
/// and Cosmic Orange, at 1x and 3x: `wheel-band/<color>-<place>@<n>x.png`. And the fast turn's
/// lag, event by event: `wheel-band/lag.txt`.
extension PocketSnapshotTests {
    static let bandPlaces: [(String, CGFloat)] = [("rim", 0.95), ("mid", 0.7), ("inner", 0.45)]

    @Test func wheelBandPicturesForTheDesignCheck() throws {
        let side = Self.tiltWheel, r = side / 2, a = -30.0 * .pi / 180  // the finger at about 2 o'clock
        for color in [WheelColor.black, .silver, .cosmicOrange] {
            for (place, k) in Self.bandPlaces {
                let finger = CGPoint(x: r + r * k * CGFloat(cos(a)), y: r + r * k * CGFloat(sin(a)))
                let lean = ClickWheel.Lean.turn(at: finger, size: side)
                #expect(abs(Double(lean.band) - Double(min(max(0.5 * k, 0.30), 0.42))) < 1e-6)
                for scale in [1, 3] {
                    let wheel = ClickWheel(
                        input: { _ in }, color: .black, catchesScroll: false, wheelSize: side,
                        buttonRadius: side * PhoneLook.buttonShare / 2, labelSpots: ClickWheel.labelSpots(size: side),
                        flat: .phone(color: color), lean: lean)
                    let renderer = ImageRenderer(content: wheel.padding(Self.tiltPad).background(Color.black))
                    renderer.scale = CGFloat(scale)
                    let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
                    if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
                       let png = bitmap.representation(using: .png, properties: [:]) {
                        let url = URL(fileURLWithPath: dir).appendingPathComponent("wheel-band/\(Self.fileName(color))-\(place)@\(scale)x.png")
                        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                        try png.write(to: url)
                    }
                }
            }
        }
    }

    /// A fast turn (170 degrees a second, an event every 8.3 ms) at mid ring: the finger's angle,
    /// the new shade's, and today's by the two readings of the restarted 80 ms linear animation
    /// (restart from where it is; or added up), in degrees behind the finger.
    @Test func wheelBandLagLog() throws {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let side = Self.tiltWheel, r = side / 2, dt = 1 / 120.0, speed = 170.0, k: CGFloat = 0.7
        var lines = ["ms\tfinger\tnew lag\ttoday restart lag\ttoday added lag"]
        var band: CGFloat?, restart = 0.0, parts: [(from: Double, at: Double)] = [], last = 0.0
        for i in 0..<36 {
            let t = Double(i) * dt, deg = speed * t
            let finger = CGPoint(x: r + r * k * CGFloat(cos(deg * .pi / 180)), y: r + r * k * CGFloat(sin(deg * .pi / 180)))
            band = ClickWheel.TurnBand.next(band, reach: k, dt: dt)
            let lean = ClickWheel.Lean.turn(at: finger, size: side, band: band)
            let shade = atan2(Double(lean.turnSpot.y) - 0.5, Double(lean.turnSpot.x) - 0.5) * 180 / .pi
            var lag = deg.truncatingRemainder(dividingBy: 360) - (shade < 0 ? shade + 360 : shade)
            if lag > 180 { lag -= 360 }
            // Today, read 1: each event starts a new 80 ms line from where the shade is.
            if i > 0 { restart += (deg - speed * dt - restart) * min(1, dt / 0.08) }
            // Today, read 2: SwiftUI adds each event's 80 ms change to the ones still running.
            parts.append((deg - last, t)); last = deg
            let added = parts.reduce(0.0) { $0 + $1.from * min(1, max(0, (t - $1.at) / 0.08)) }
            lines.append(String(format: "%.1f\t%.1f\t%.2f\t%.1f\t%.1f", t * 1000, deg, abs(lag), deg - restart, deg - added))
        }
        let url = URL(fileURLWithPath: dir).appendingPathComponent("wheel-band/lag.txt")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
    }
}
