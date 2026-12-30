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


    /// A fast turn (170 degrees a second, an event every 8.3 ms) at mid ring: the finger's angle,
    /// the new shade's, and today's by the two readings of the restarted 80 ms linear animation
    /// (restart from where it is; or added up), in degrees behind the finger.
}
