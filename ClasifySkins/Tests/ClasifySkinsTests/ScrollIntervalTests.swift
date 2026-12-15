import Testing

@testable import ClasifySkins

/// CLA-251 (Jason 14:31 JST 12-13): scrolling names draw 30 times a second on the Mac, as
/// before, and at the display's rate on the phone.
@Suite(.timed) struct ScrollIntervalTests {
    @Test func theMacKeepsThirtyASecondAndThePhoneAsksForTheDisplayRate() {
        #expect(PocketMeasures().scrollInterval == 1.0 / 30)
        #expect(PocketMeasures(screenHeight: 224).scrollInterval == 1.0 / 30)  // the nano
        #expect(PocketMeasures.phone.scrollInterval == 1.0 / 120)
    }
}
