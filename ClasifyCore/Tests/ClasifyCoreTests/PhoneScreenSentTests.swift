import Testing
@testable import ClasifyCore

/// iPhone Duo (CTO 12-23): until the inner album screen ships, a wide window is sent as tall.
@Suite struct PhoneScreenSentTests {
    @Test func aWideWindowIsSentAsTallWhileTheInnerScreenIsOff() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aWideWindowIsSentAsTallWhileTheInnerScreenIsOff") }

        let wide = PhoneScreen.shape(width: 951, height: 669)
        #expect(wide == .wide && PhoneScreen.sent(wide, innerScreenShown: false) == .tall)
        #expect(PhoneScreen.sent(PhoneScreen.shape(width: 466, height: 678), innerScreenShown: false) == .short)
        #expect(PhoneScreen.sent(PhoneScreen.shape(width: 440, height: 956), innerScreenShown: false) == .tall)
    }

    /// #1184: with the album screen off, the app never turns, whatever the display. It is on.
    @Test func theAppStaysUprightWhileTheInnerScreenIsOff() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theAppStaysUprightWhileTheInnerScreenIsOff") }

        #expect(PhoneScreen.innerScreenShown)
        for side in [0.0, 320, 375, 402, 414, 440, 466, 669, 744, 1024] {
            for allowed in [false, true] {
                #expect(!PhoneScreen.turns(sidewaysAllowed: allowed, displayShortSide: side, innerScreenShown: false), "\(side)")
            }
        }
        #expect(PhoneScreen.sent(PhoneScreen.shape(width: 956, height: 440), innerScreenShown: false) == .tall)
        #expect(PhoneScreen.sent(PhoneScreen.shape(width: 956, height: 440), displayShortSide: 440, innerScreenShown: false) == .tall)
        // On: a phone on its side and the Duo's inner display get the album screen.
        #expect(PhoneScreen.sent(PhoneScreen.shape(width: 956, height: 440), displayShortSide: 440) == .wide)
        #expect(PhoneScreen.turns(sidewaysAllowed: true, displayShortSide: 440))
    }

    @Test func onceOnTheAppTurnsOnPhonesAndTheInnerDisplayOnly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onceOnTheAppTurnsOnPhonesAndTheInnerDisplayOnly") }

        for side in [320.0, 375, 440, 669, 744] {
            #expect(PhoneScreen.turns(sidewaysAllowed: true, displayShortSide: side, innerScreenShown: true), "\(side)")
            #expect(!PhoneScreen.turns(sidewaysAllowed: false, displayShortSide: side, innerScreenShown: true), "\(side)")
        }
        #expect(!PhoneScreen.turns(sidewaysAllowed: true, displayShortSide: 466, innerScreenShown: true))
        #expect(!PhoneScreen.turns(sidewaysAllowed: true, displayShortSide: 0, innerScreenShown: true))
    }

    /// #1184 (CTO): the Duo's outer display never shows the album screen, also when iOS gives
    /// the app a 951 x 669 window there on the way to the background.
    @Test func aWideWindowOnTheOuterDisplayIsSentAsShort() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aWideWindowOnTheOuterDisplayIsSentAsShort") }

        #expect(PhoneScreen.sent(.wide, displayShortSide: 466) == .short)
        #expect(PhoneScreen.sent(.wide, displayShortSide: 466, innerScreenShown: false) == .short)
        #expect(PhoneScreen.sent(.wide, displayShortSide: 669, innerScreenShown: true) == .wide)  // the inner display
        #expect(PhoneScreen.sent(.wide, displayShortSide: 440, innerScreenShown: true) == .wide)  // a phone on its side
        #expect(PhoneScreen.sent(.wide, displayShortSide: 0, innerScreenShown: true) == .wide)  // no display known yet
        #expect(PhoneScreen.sent(.wide, displayShortSide: 669, innerScreenShown: false) == .tall)
        #expect(PhoneScreen.sent(.short, displayShortSide: 466) == .short && PhoneScreen.sent(.tall, displayShortSide: 440) == .tall)
    }
}
