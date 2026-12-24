import Testing
@testable import ClasifyCore

/// "iPhone lists 6 rows" (Jason's OK 01:48 JST 12-14): the iPhone's song and album lists show 6
/// two-line rows, the Mac's 5. Activation's row keeps 5 on both. The wheel moves one row a click.
@Suite struct PhoneListRowsTests {
    func on(_ platform: Platform, _ s: AppState) -> AppState {
        var s = s
        s.platform = platform
        return s
    }

    @Test func thePhoneShowsSixTwoLineRowsAndTheMacFive() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePhoneShowsSixTwoLineRowsAndTheMacFive") }

        #expect(Features(.mac).twoLineRows == 5 && Features(.macStore).twoLineRows == 5 && Features(.phone).twoLineRows == 6)
        for (platform, rows) in [(Platform.mac, 5), (.macStore, 5), (.phone, 6)] {
            var s = on(platform, mainMenu())
            for screen in [Screen.tracks(playlist: "focus"), .albums] {
                s.stack = [Frame(screen: .main), Frame(screen: screen)]
                #expect(s.shownRows == rows, "\(platform) \(screen)")
            }
            s.stack = [Frame(screen: .main), Frame(screen: .activation)]
            #expect(s.shownRows == trackRows, "\(platform) activation")
            s.stack = [Frame(screen: .main), Frame(screen: .playlists)]
            #expect(s.shownRows == visibleRows, "\(platform) one-line list")
        }
    }

    @Test func thePhoneSongListScrollsInSixRows() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePhoneSongListScrollsInSixRows") }

        var s = on(.phone, mainMenu())
        send(&s, openFocus(1))  // 8 songs
        send(&s, .wheel(5), now: 101)
        #expect(s.top.sel == 5 && s.top.off == 0)  // the 6th row still shows: no scroll
        send(&s, .wheel(1), now: 102)
        #expect(s.top.sel == 6 && s.top.off == 1)  // one row a click
        send(&s, .wheel(9), now: 103)
        #expect(s.top.sel == 7 && s.top.off == 2)  // the last row is the 6th that shows
        send(&s, .select, .menu, now: 104)  // play it, then back: the rows stay
        #expect(s.shownRows == 6 && s.top.sel == 7 && s.top.off == 2)
        send(&s, .wheel(-5), now: 105)
        #expect(s.top.sel == 2 && s.top.off == 2)  // the top row that shows
        send(&s, .wheel(-1), now: 106)  // a slow click: no wheel speed-up
        #expect(s.top.sel == 1 && s.top.off == 1)
        send(&s, .wheel(-9), now: 107)
        #expect(s.top.sel == 0 && s.top.off == 0)
    }

    @Test func theMacSongListStillScrollsInFiveRows() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacSongListStillScrollsInFiveRows") }

        var s = mainMenu()
        send(&s, openFocus(1))
        send(&s, .wheel(4))
        #expect(s.top.sel == 4 && s.top.off == 0)
        send(&s, .wheel(1))
        #expect(s.top.sel == 5 && s.top.off == 1)
        send(&s, .wheel(9))
        #expect(s.top.sel == 7 && s.top.off == 3)
    }
}
