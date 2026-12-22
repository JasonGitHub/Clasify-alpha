import Testing
@testable import ClasifyCore

/// iPhone Duo (CTO 12-23): until the inner album screen ships, a wide window is sent as tall.
@Suite struct PhoneScreenSentTests {
    @Test func aWideWindowIsSentAsTallWhileTheInnerScreenIsOff() {
        #expect(!PhoneScreen.innerScreenShown)
        let wide = PhoneScreen.shape(width: 951, height: 669)
        #expect(wide == .wide && PhoneScreen.sent(wide) == .tall)
        #expect(PhoneScreen.sent(PhoneScreen.shape(width: 466, height: 678)) == .short)
        #expect(PhoneScreen.sent(PhoneScreen.shape(width: 440, height: 956)) == .tall)
    }

    @Test func aWideWindowIsSentAsWideOnceTheInnerScreenIsOn() {
        #expect(PhoneScreen.sent(.wide, innerScreenShown: true) == .wide)
        #expect(PhoneScreen.sent(.short, innerScreenShown: true) == .short && PhoneScreen.sent(.tall, innerScreenShown: true) == .tall)
    }
}
