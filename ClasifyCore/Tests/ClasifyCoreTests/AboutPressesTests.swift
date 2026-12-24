import Testing
@testable import ClasifyCore

/// Jason 16:02 JST 12-23 ("Do we still need the click lab? If not remove"): the hidden Click lab
/// is gone. 7 Center presses on About's top step act as any press there: no switch, no toast,
/// no saved setting, About stays.
@Suite struct AboutPressesTests {
    @Test func sevenPressesOnAboutNoLongerTurnOnALab() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) sevenPressesOnAboutNoLongerTurnOnALab") }

        var s = mainMenu()
        s.platform = .phone
        s.stack.append(Frame(screen: .settings))
        s.top.sel = s.rows(for: s.top).firstIndex(of: .about) ?? -1
        send(&s, .select, now: 1000)
        #expect(s.top.screen == .about && s.top.off == 0)
        let settings = s.settings
        for i in 0..<7 { send(&s, .select, now: 1002 + Double(i) * 0.3) }
        #expect(s.top.screen == .about && s.top.off == 0)
        #expect(s.toast.isEmpty)
        #expect(s.settings == settings)
    }
}
