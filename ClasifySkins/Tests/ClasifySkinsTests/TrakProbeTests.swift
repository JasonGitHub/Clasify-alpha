import Testing

@testable import ClasifySkins

/// PROBE ONLY (round 6): prints the Core Text widths on the Mac runner.
@MainActor
struct TrakProbeTests {
    @Test func printWidths() {
        for line in TrakProbe.lines(k: 440 * PhoneLook.screenShare / Pocket.screenWidth) { print("TRAK " + line) }
        for line in TrakProbe.round7(k: 440 * PhoneLook.screenShare / Pocket.screenWidth) { print("TRAK " + line) }
    }
}
