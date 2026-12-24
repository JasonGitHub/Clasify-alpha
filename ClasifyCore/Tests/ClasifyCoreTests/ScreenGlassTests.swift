import Testing
@testable import ClasifyCore

/// CLA-227 (Jason 09:19 JST 12-14): the iPhone's Settings "Screen" row, before Clicker, picks
/// the screens' background: Blue or White. It is saved. White is the default when nothing is
/// saved (Jason 17:34 JST 12-14). The Mac and the store app have no such row, stay Blue and save
/// nothing new.
@Suite struct ScreenGlassTests {
    func phone() -> AppState {
        var s = mainMenu()
        s.platform = .phone
        return s
    }

    @Test func onlyThePhoneHasTheScreenRowBeforeClicker() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyThePhoneHasTheScreenRowBeforeClicker") }

        #expect(Features(.phone).screenGlassChoice && !Features(.mac).screenGlassChoice && !Features(.macStore).screenGlassChoice)
        let rows = phone().rows(for: Frame(screen: .settingsGroup(.screen)))  // CLA-373: the Screen group's first row
        #expect(rows.first == .screenGlass)
        #expect(!mainMenu().rows(for: Frame(screen: .settings)).contains(.screenGlass))
        var store = mainMenu()
        store.platform = .macStore
        #expect(!store.rows(for: Frame(screen: .settings)).contains(.screenGlass))
    }

    @Test func aPressOnTheRowTurnsBlueToWhiteAndBack() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPressOnTheRowTurnsBlueToWhiteAndBack") }

        var s = phone()
        #expect(s.screenGlass == .blue && ScreenGlass.blue.next == .white && ScreenGlass.white.next == .blue)
        s.stack.append(Frame(screen: .settings))
        s.stack.append(Frame(screen: .settingsGroup(.screen)))  // CLA-373
        s.top.sel = s.rows(for: s.top).firstIndex(of: .screenGlass) ?? -1
        send(&s, .select)
        #expect(s.screenGlass == .white && s.top.screen == .settingsGroup(.screen) && s.settings.screenGlass == .white)
        send(&s, .select)
        #expect(s.screenGlass == .blue && s.settings.screenGlass == .blue)
    }

    @Test func blueAndWhiteAreBothSaved() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) blueAndWhiteAreBothSaved") }

        let store = FakeSettings()
        var saved = Settings()
        saved.screenGlass = .white
        saved.save(to: store)
        #expect(store.values["settings.screenGlass"] == "White")
        #expect(Settings(from: store).screenGlass == .white)
        saved.screenGlass = .blue
        saved.save(to: store)
        #expect(store.values["settings.screenGlass"] == "Blue")
        #expect(Settings(from: store).screenGlass == .blue)
        var s = phone()
        s.settings = Settings(from: store)
        #expect(s.screenGlass == .blue)  // a saved Blue stays Blue
        #expect(s.settings.screenGlass == .blue)
    }

    @Test func thePhoneIsWhiteUntilAChoiceIsSaved() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePhoneIsWhiteUntilAChoiceIsSaved") }

        let store = FakeSettings()
        var s = phone()
        s.settings = Settings(from: store)
        #expect(Settings(from: store).screenGlass == nil)  // never chosen
        #expect(s.screenGlass == .white)
        store.values["settings.screenGlass"] = "Pink"
        s.settings = Settings(from: store)
        #expect(s.screenGlass == .white)  // an unknown value gives the default
        // The first save writes the White it shows.
        s.settings.save(to: store)
        #expect(store.values["settings.screenGlass"] == "White")
    }

    @Test func theMacStaysBlueAndSavesNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacStaysBlueAndSavesNothing") }

        let store = FakeSettings()
        var mac = mainMenu()
        mac.settings = Settings(from: store)
        #expect(mac.screenGlass == .blue)
        store.values["settings.screenGlass"] = "White"  // not written by a Mac, but even so
        mac.settings = Settings(from: store)
        #expect(mac.screenGlass == .blue)
        let empty = FakeSettings()
        mac.settings.save(to: empty)
        #expect(empty.values["settings.screenGlass"] == nil)
    }
}
