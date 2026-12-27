import Testing
@testable import ClasifyCore

/// Tech debt row 7: `Duration.inSeconds`, the one rule for a clock's duration in seconds.
@Suite struct DurationSecondsTests {
    @Test func secondsWithTheirFraction() {
        #expect(Duration.zero.inSeconds == 0)
        #expect(Duration.seconds(3).inSeconds == 3)
        #expect(Duration.milliseconds(250).inSeconds == 0.25)
        #expect(Duration.milliseconds(-1500).inSeconds == -1.5)
    }

    @Test func theSameAsTheCopiesItReplaces() {
        for d: Duration in [.nanoseconds(1), .microseconds(123_457), .milliseconds(16_667), .seconds(86_400)] {
            let copy = Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
            #expect(d.inSeconds == copy)
        }
    }
}
