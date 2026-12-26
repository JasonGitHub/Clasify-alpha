import Testing
@testable import ClasifyCore

/// iPhone Duo (CTO 12-23): the shape the app sends. The inner album screen has shipped, so a
/// wide window on a phone or the inner display is sent as wide. (The tests of the old "inner
/// screen off" switch went with the switch, debt clean-up B.)
@Suite struct PhoneScreenSentTests {
    @Test func aPhoneOnItsSideGetsTheAlbumScreen() {
        #expect(PhoneScreen.sent(PhoneScreen.shape(width: 956, height: 440), displayShortSide: 440) == .wide)
        #expect(PhoneScreen.turning(sidewaysAllowed: true, displayShortSide: 440) != .upright)
    }

    @Test func onceOnTheAppTurnsOnPhonesAndTheInnerDisplayOnly() {
        for side in [320.0, 375, 440, 669, 744] {
            #expect(PhoneScreen.turning(sidewaysAllowed: true, displayShortSide: side) != .upright, "\(side)")
            #expect(PhoneScreen.turning(sidewaysAllowed: false, displayShortSide: side) == .upright, "\(side)")
        }
        #expect(PhoneScreen.turning(sidewaysAllowed: true, displayShortSide: 466) == .upright)
        #expect(PhoneScreen.turning(sidewaysAllowed: true, displayShortSide: 0) == .upright)
    }

    /// #1184 (CTO): the Duo's outer display never shows the album screen, also when iOS gives
    /// the app a 951 x 669 window there on the way to the background.
    @Test func aWideWindowOnTheOuterDisplayIsSentAsShort() {
        #expect(PhoneScreen.sent(.wide, displayShortSide: 466) == .short)
        #expect(PhoneScreen.sent(.wide, displayShortSide: 669) == .wide)  // the inner display
        #expect(PhoneScreen.sent(.wide, displayShortSide: 440) == .wide)  // a phone on its side
        #expect(PhoneScreen.sent(.wide, displayShortSide: 0) == .wide)  // no display known yet
        #expect(PhoneScreen.sent(.short, displayShortSide: 466) == .short && PhoneScreen.sent(.tall, displayShortSide: 440) == .tall)
    }
}
