import Testing
@testable import ClasifyCore

/// #809: the center held on Now Playing adds the playing song to the library, on the iPhone.
@Suite struct HoldCenterTests {
    @Test func theCenterHoldsNowhereUntilTheIPhonesWriterIsBuilt() {
        var mac = playing(2)
        #expect(mac.top.screen == .now && !mac.features.libraryAdd && !mac.centerHoldAdds)
        mac.platform = .phone
        mac.service = .appleMusic
        #expect(!Features(.phone).libraryAdd && !Features(.macStore).libraryAdd && !mac.centerHoldAdds)
    }

    /// A hold that comes where it cannot add (a race: the song or the screen changed) does
    /// nothing: no Select, no toast, no effect.
    @Test func aHoldCenterThatCannotAddDoesNothing() {
        for start in [playing(2), mainMenu()] {
            var s = start
            let before = (s.stack, s.nowMode, s.toast, s.isPlaying)
            #expect(send(&s, .holdCenter) == [])
            #expect(s.stack == before.0 && s.nowMode == before.1 && s.toast == before.2 && s.isPlaying == before.3)
        }
    }

    @Test func theHoldIsThePersonsInput() {
        #expect(Action.holdCenter.isUserInput)
    }
}
