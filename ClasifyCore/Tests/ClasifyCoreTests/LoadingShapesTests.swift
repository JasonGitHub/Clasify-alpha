import Testing
@testable import ClasifyCore

/// CLA-337: the iPhone draws row shapes while a list loads (`Features.loadingShapes`). Only the
/// drawing changes: the reducer has no switch for it.
@Suite struct LoadingShapesTests {
    @Test func onlyThePhoneDrawsShapes() {
        #expect(Features(.phone).loadingShapes)
        #expect(!Features(.mac).loadingShapes && !Features(.macStore).loadingShapes)
    }

    /// The wheel, Center and MENU on a list that loads act on the phone as on the Mac: the
    /// same screens, selection and loading state after each press.
    @Test func inputWhileAListLoadsActsAsBefore() {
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
}
