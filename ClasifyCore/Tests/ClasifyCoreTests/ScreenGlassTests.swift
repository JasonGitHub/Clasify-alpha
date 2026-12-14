import Testing
@testable import ClasifyCore

/// CLA-227 (Jason 09:19 JST 12-14): the iPhone's Settings "Screen" row, before Clicker, picks
/// the screens' background: Blue (the default, as built) or White. It is saved. The Mac and the
/// store app have no such row and save nothing new.
@Suite struct ScreenGlassTests {
    func phone() -> AppState {
        var s = mainMenu()
        s.platform = .phone
        return s
    }

    @Test func onlyThePhoneHasTheScreenRowBeforeClicker() {
        #expect(Features(.phone).screenGlassChoice && !Features(.mac).screenGlassChoice && !Features(.macStore).screenGlassChoice)
        let rows = phone().rows(for: Frame(screen: .settings))
        #expect(rows.firstIndex(of: .screenGlass).map { rows[$0 + 1] } == .clicker)
        #expect(!mainMenu().rows(for: Frame(screen: .settings)).contains(.screenGlass))
        var store = mainMenu()
        store.platform = .macStore
        #expect(!store.rows(for: Frame(screen: .settings)).contains(.screenGlass))
    }

    @Test func aPressOnTheRowTurnsBlueToWhiteAndBack() {
        var s = phone()
        #expect(s.screenGlass == .blue && ScreenGlass.blue.next == .white && ScreenGlass.white.next == .blue)
        s.stack.append(Frame(screen: .settings))
        s.top.sel = s.rows(for: s.top).firstIndex(of: .screenGlass) ?? -1
        send(&s, .select)
        #expect(s.screenGlass == .white && s.top.screen == .settings && s.settings.screenGlass == .white)
        send(&s, .select)
        #expect(s.screenGlass == .blue && s.settings.screenGlass == .blue)
    }

    @Test func whiteIsSavedAndBlueWritesNothing() {
        let store = FakeSettings()
        var saved = Settings()
        saved.screenGlass = .white
        saved.save(to: store)
        #expect(store.values["settings.screenGlass"] == "White")
        #expect(Settings(from: store).screenGlass == .white)
        saved.screenGlass = .blue
        saved.save(to: store)
        #expect(store.values["settings.screenGlass"] == nil)
        #expect(Settings(from: store).screenGlass == .blue)
        store.values["settings.screenGlass"] = "Pink"
        #expect(Settings(from: store).screenGlass == .blue)  // an unknown value gives the default
        store.values["settings.screenGlass"] = "White"
        var s = phone()
        s.settings = Settings(from: store)
        #expect(s.screenGlass == .white)  // the state takes the loaded value
    }
}
