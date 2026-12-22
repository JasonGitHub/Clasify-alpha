import Testing
@testable import ClasifyCore

/// iPhone Duo (CTO 12-23): until the inner album screen ships, a wide window is sent as tall.
@Suite struct PhoneScreenSentTests {
    @Test func aWideWindowIsSentAsTallWhileTheInnerScreenIsOff() {
        let wide = PhoneScreen.shape(width: 951, height: 669)
        #expect(wide == .wide && PhoneScreen.sent(wide, innerScreenShown: false) == .tall)
        #expect(PhoneScreen.sent(PhoneScreen.shape(width: 466, height: 678), innerScreenShown: false) == .short)
        #expect(PhoneScreen.sent(PhoneScreen.shape(width: 440, height: 956), innerScreenShown: false) == .tall)
    }

    /// #1184: the album screen ships: the Duo's inner display held wide and an iPhone on its side are sent as wide.
    @Test func theInnerScreenIsOn() {
        #expect(PhoneScreen.innerScreenShown)
        #expect(PhoneScreen.sent(PhoneScreen.shape(width: 951, height: 669)) == .wide)
        #expect(PhoneScreen.sent(PhoneScreen.shape(width: 956, height: 440)) == .wide)
        #expect(PhoneScreen.sent(PhoneScreen.shape(width: 466, height: 678)) == .short)
        #expect(PhoneScreen.sent(PhoneScreen.shape(width: 440, height: 956)) == .tall)
    }

    @Test func aWideWindowIsSentAsWideOnceTheInnerScreenIsOn() {
        #expect(PhoneScreen.sent(.wide, innerScreenShown: true) == .wide)
        #expect(PhoneScreen.sent(.short, innerScreenShown: true) == .short && PhoneScreen.sent(.tall, innerScreenShown: true) == .tall)
    }

    /// #1184 (CTO): the Duo's outer display never shows the album screen, also when iOS gives
    /// the app a 951 x 669 window there on the way to the background.
    @Test func aWideWindowOnTheOuterDisplayIsSentAsShort() {
        #expect(PhoneScreen.sent(.wide, displayShortSide: 466) == .short)
        #expect(PhoneScreen.sent(.wide, displayShortSide: 466, innerScreenShown: false) == .short)
        #expect(PhoneScreen.sent(.wide, displayShortSide: 669) == .wide)  // the inner display
        #expect(PhoneScreen.sent(.wide, displayShortSide: 440) == .wide)  // a phone on its side
        #expect(PhoneScreen.sent(.wide, displayShortSide: 0) == .wide)  // no display known yet
        #expect(PhoneScreen.sent(.wide, displayShortSide: 669, innerScreenShown: false) == .tall)
        #expect(PhoneScreen.sent(.short, displayShortSide: 466) == .short && PhoneScreen.sent(.tall, displayShortSide: 440) == .tall)
    }
}
