import CoreGraphics
import Testing

@testable import ClasifySkins

/// The Hello screen's times (Round 13, card AT, changes 161 to 168 and 178).
@Suite struct HelloTests {
    func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.001 }




    /// Change 178: the text comes 2 s after the T5 light ends, not after 3 pulses.

    /// CLA-86: a hint label stays solid and only its glow pulses, 0 to 1 to 0 in 2.4 s, each
    /// half eased in and out.

    /// Card BQ, change 287: the fingertip dot shows the turn (the mock's `fgr` and `fgo`). Card
    /// AW: the turn hint after 2 s (change 179); after the first turn, the press hint after 3 pulses.

    /// Change 288: until the device has arrived, Hello stays at its start with nothing written,
    /// at any clock. Then it runs from `helloAt` (Jason, build 233: a whole word flashed).
}
