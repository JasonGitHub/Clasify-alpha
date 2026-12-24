import Testing
@testable import ClasifyCore

/// CLA-337: the iPhone draws row shapes while a list loads (`Features.loadingShapes`). Only the
/// drawing changes: the reducer has no switch for it.
@Suite struct LoadingShapesTests {
    @Test func onlyThePhoneDrawsShapes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyThePhoneDrawsShapes") }

        #expect(Features(.phone).loadingShapes)
        #expect(!Features(.mac).loadingShapes && !Features(.macStore).loadingShapes)
    }

    /// The wheel, Center and MENU on a list that loads act on the phone as on the Mac: the
    /// same screens, selection and loading state after each press.
    @Test func inputWhileAListLoadsActsAsBefore() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) inputWhileAListLoadsActsAsBefore") }

        var mac = mainMenu()
        send(&mac, .wheel(1), .select)  // Playlists, not read yet
        #expect(mac.top.screen == .playlists && mac.top.loading)
        var phone = mac
        phone.platform = .phone
        func same(_ step: String) {
            #expect(phone.stack == mac.stack, "\(step)")
            #expect(phone.top.loading == mac.top.loading && phone.top.sel == mac.top.sel, "\(step)")
        }
        for (name, action) in [("wheel down", Action.wheel(1)), ("wheel up", .wheel(-1)), ("center", .select)] {
            let a = send(&mac, action), b = send(&phone, action)
            #expect(a == b, "\(name)")
            same(name)
        }
        #expect(phone.top.screen == .playlists && phone.top.loading)  // still loading, nothing moved
        send(&mac, .menu)
        send(&phone, .menu)
        same("menu")
        #expect(phone.top.screen == .main)
    }

    /// The shapes' selection bar is on row 0: a list of the 4 shape screens opens loading with
    /// row 0 selected, so the real selection lands on row 0 too. (The song panel that a cover
    /// tap opens on the playing song is the one place the selection moves when the read comes
    /// in, CLA-257: `ReducerTests` checks that.)
    @Test func aListThatLoadsOpensOnRowZero() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aListThatLoadsOpensOnRowZero") }

        var s = mainMenu()
        s.platform = .phone
        let count = s.rows(for: s.top).count
        var seen: [String] = []
        for i in 0..<count {
            var t = s
            send(&t, .wheel(i), .select)
            guard t.top.loading else { continue }
            switch t.top.screen {
            case .tracks, .albums, .playlists, .artists:
                #expect(t.top.sel == 0 && t.top.off == 0, "\(t.top.screen)")
                seen.append("\(t.top.screen)")
            default: break
            }
        }
        #expect(!seen.isEmpty)
    }
}
