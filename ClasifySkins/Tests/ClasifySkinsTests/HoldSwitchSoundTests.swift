import ClasifyCore
import Testing

@testable import ClasifySkins

/// CLA-455: the hold switch's sounds, and the "Hold Switch" row's pictures, the SE and the Pro Max:
/// `phone-<phone>-cla455-row-<show|hide>.png`.
extension InnerSoundTests {
    /// Each change is one tap, never two, and no click (CLA-468): the skin and `HapticFeel` add none.
    @Test func theHoldSwitchTapsOncePerChangeAndNeverClicks() {
        let p = Phone(PocketSnapshotTests().phoneLibrary())
        #expect(p.state.clicker)
        #expect(p.finger(.setHold(true)) == Sound(clicks: 0, taps: 1) && p.state.hold)
        #expect(p.finger(.setHold(true)) == Sound())  // the same end
        #expect(p.finger(.setHold(false)) == Sound(clicks: 0, taps: 1) && !p.state.hold)
        #expect(p.finger([.setHold(true), .setHold(false)]) == Sound(clicks: 0, taps: 2))  // there and back in one touch
    }

    /// CLA-461: with hold on a press on the wheel clicks and taps once, as with hold off, and does
    /// nothing. A turn, a tap on the screen and, in the dark, every input are silent.
    @Test func withHoldOnOnlyAPressOnTheLitWheelSounds() {
        let presses: [Action] = [.select, .menu, .play, .next, .prev]
        let p = Phone(PocketSnapshotTests().phoneLibrary())
        _ = p.finger(.setHold(true))
        let still = p.state
        for press in presses { #expect(p.finger(press) == Sound(clicks: 1, taps: 1), "\(press)") }
        #expect(p.finger([.wheel(1), .wheel(1), .wheelFollow(turned: 40), .nowCoverTap, .toggleShuffle, .cycleRepeat]) == Sound())
        #expect(p.state.stack == still.stack && p.state.isPlaying == still.isPlaying && p.state.shuffle == still.shuffle)
        var dark = still
        dark.backlightDark = true
        let asleep = Phone(dark)
        #expect(asleep.finger(presses + [.wheel(1), .nowCoverTap]) == Sound())
        #expect(asleep.state.backlightDark && asleep.state.hold)
    }

    @Test func theSwitchsTapFollowsHaptics() {
        var s = PocketSnapshotTests().phoneLibrary()
        s.clicker = false
        #expect(Phone(s).finger(.setHold(true)) == Sound(clicks: 0, taps: 1))
        s.clicker = true
        s.haptics = .off
        #expect(Phone(s).finger(.setHold(true)) == Sound())
    }
}

extension PocketSnapshotTests {
    @Test func theHoldSwitchRowShowsShowAndHide() throws {
        for phone in Self.phones where phone.name != "16" {
            var s = phoneLibrary()
            s.stack = [Frame(screen: .main), Frame(screen: .settings), Frame(screen: .settingsGroup(.wheel))]
            s.top.sel = try #require(s.rows(for: s.top).firstIndex(of: .holdSwitch))
            #expect(s.top.sel == 2)
            for shown in [true, false] {
                s.holdSwitchShown = shown
                let word = shown ? "Show" : "Hide"
                #expect(Labels.row(.holdSwitch, on: .settingsGroup(.wheel), in: s) == Labels.RowText(label: "Hold Switch", value: word))
                try renderPhone(s, phone, "cla455-row-" + word.lowercased())
            }
        }
    }
}
