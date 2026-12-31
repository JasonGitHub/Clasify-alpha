import ClasifyCore
import Testing

@testable import ClasifySkins

/// CLA-455: the hold switch's sounds, and the "Hold Switch" row's pictures, the SE and the Pro Max:
/// `phone-<phone>-cla455-row-<show|hide>.png`.
extension InnerSoundTests {
    /// Each change is one click and one tap, never two: the skin and `HapticFeel` add none.
    @Test func theHoldSwitchClicksAndTapsOncePerChange() {
        let p = Phone(PocketSnapshotTests().phoneLibrary())
        #expect(p.finger(.setHold(true)) == Sound(clicks: 1, taps: 1) && p.state.hold)
        #expect(p.finger(.setHold(true)) == Sound())  // the same end
        #expect(p.finger(.setHold(false)) == Sound(clicks: 1, taps: 1) && !p.state.hold)
        #expect(p.finger([.setHold(true), .setHold(false)]) == Sound(clicks: 2, taps: 2))  // there and back in one touch
    }

    @Test func aLockedControlMakesNoSound() {
        let p = Phone(PocketSnapshotTests().phoneLibrary())
        _ = p.finger(.setHold(true))
        #expect(p.finger([.select, .menu, .play, .next, .prev, .wheel(1), .wheel(1), .nowCoverTap, .toggleShuffle]) == Sound())
        #expect(p.state.stack.count == 1)
    }

    @Test func theSwitchFollowsClickerAndHaptics() {
        var s = PocketSnapshotTests().phoneLibrary()
        s.clicker = false
        #expect(Phone(s).finger(.setHold(true)) == Sound(clicks: 0, taps: 1))
        s.clicker = true
        s.haptics = .off
        #expect(Phone(s).finger(.setHold(true)) == Sound(clicks: 1, taps: 0))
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
