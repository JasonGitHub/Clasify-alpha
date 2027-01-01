import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-373 (Jason "Perfect. I like this one. Go build this." 03:40 JST 12-18, Designer 2's spec
/// settings-groups-build-spec.md): the iPhone's Settings in groups. Real-size pictures for
/// Designer 2's MATCH, the SE and the Pro Max, White and Blue, 2x and 1x:
/// `phone-<phone>-cla373-<glass>-<state>.png` and `...-1x.png`. The states: the top list with
/// each group row selected, each group's list, Brightness opened from Screen, and the top list
/// after MENU from each group.
extension PocketSnapshotTests {
    @Test func theGroupRowsAndTheirTitles() {
        var s = phoneLibrary()
        s.stack = [Frame(screen: .main), Frame(screen: .settings)]
        #expect(s.rows(for: s.top).map { Labels.row($0, on: .settings, in: s).label }
            == ["Shuffle", "Repeat", "Offline Mode", "Music", "Screen", "Body", "Controls", "Lock Screen", "About"])
        #expect(Labels.title(.settingsGroup(.wheel), in: s) == "Controls")  // CLA-464
        for group in SettingsGroup.allCases {
            #expect(Labels.row(.settingsGroup(group), on: .settings, in: s) == Labels.RowText(label: group.title, opens: true))
            #expect(Labels.title(.settingsGroup(group), in: s) == group.title)
        }
        func labels(_ group: SettingsGroup) -> [String] {
            s.rows(for: Frame(screen: .settingsGroup(group))).map { Labels.row($0, on: .settingsGroup(group), in: s).label }
        }
        #expect(labels(.music) == ["Library", "Artists", "Cover Flow", "Audio Quality"])
        #expect(labels(.screen) == ["Dark Mode", "Brightness"])
        #expect(labels(.wheel) == ["Clicker", "Haptics", "Hold Switch"])  // CLA-408: the color is in Body
        // The Mac has no group.
        var mac = sampleState()
        mac.stack = [Frame(screen: .main), Frame(screen: .settings)]
        #expect(!mac.rows(for: mac.top).contains { if case .settingsGroup = $0 { true } else { false } })
    }

    @Test func settingsGroupsPicturesForTheDesignCheck() throws {
        let cover = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let art = Artwork { _ in cover }
        for phone in Self.phones where phone.name != "16" {
            for glass in [ScreenGlass.white] {
                var base = phoneLibrary()
                base.phoneLook = glass
                func save(_ stack: [Screen], sel: Int, _ name: String) throws -> Snapshot {
                    var s = base
                    s.stack = stack.map { Frame(screen: $0) }
                    s.top.sel = sel
                    let full = "cla373-\(glass.rawValue.lowercased())-\(name)"
                    let shot = try renderPhone(s, phone, full, artwork: art)
                    try savePhone1x(s, phone, full, artwork: art)
                    return shot
                }
                let top: [Screen] = [.main, .settings]
                let topRows = base.rows(for: Frame(screen: .settings))
                let first = try save(top, sel: 0, "top")
                let color = glassColor(first, phone, x: 150, up: 4)
                #expect(isWhiteGlass(color), "\(phone.name) \(glass): the top list's background")
                for group in SettingsGroup.allCases {
                    let at = try #require(topRows.firstIndex(of: .settingsGroup(group)))
                    _ = try save(top, sel: at, "top-\(group.rawValue)")
                    _ = try save(top + [.settingsGroup(group)], sel: 0, group.rawValue)
                }
                let brightnessRow = try #require(base.rows(for: Frame(screen: .settingsGroup(.screen))).firstIndex(of: .brightness))
                _ = try save(top + [.settingsGroup(.screen)], sel: brightnessRow, "screen-brightness-row")
                _ = try save(top + [.settingsGroup(.screen), .brightness], sel: 0, "screen-brightness")
            }
        }
    }

    /// CLA-464: the group's new name, on Settings and on its own screen, Light and Dark, for the
    /// designer: `phone-pro-max-cla464-<settings|controls>-<glass>.png`.
    @Test func theControlsNamePicturesForTheDesignCheck() throws {
        let phone = try #require(Self.phones.first { $0.name == "pro-max" })
        for glass in [ScreenGlass.white, .dark] {
            var s = holdPhone(glass, hold: false)
            s.stack = [Frame(screen: .main), Frame(screen: .settings)]
            s.top.sel = try #require(s.rows(for: s.top).firstIndex(of: .settingsGroup(.wheel)))
            _ = try renderDark(s, phone, "cla464-settings-\(glass.rawValue.lowercased())", artwork: .none)
            s.stack.append(Frame(screen: .settingsGroup(.wheel)))
            _ = try renderDark(s, phone, "cla464-controls-\(glass.rawValue.lowercased())", artwork: .none)
        }
    }

    /// MENU from a group's list comes back to the top list with the group row selected. The
    /// picture: `phone-pro-max-cla373-menu-back-<group>.png`.
    @Test func menuFromAGroupComesBackToTheGroupRow() throws {
        let phone = try #require(Self.phones.first { $0.name == "pro-max" })
        let env = Dependencies(now: { 100 }, random: { _ in 0 })
        for group in SettingsGroup.allCases {
            var s = phoneLibrary()
            s.stack = [Frame(screen: .main), Frame(screen: .settings)]
            let at = try #require(s.rows(for: s.top).firstIndex(of: .settingsGroup(group)))
            s.top.sel = at
            _ = reduce(&s, .select, env)
            #expect(s.top.screen == .settingsGroup(group) && s.top.sel == 0)
            _ = reduce(&s, .menu, env)
            #expect(s.top.screen == .settings && s.top.sel == at)
            try renderPhone(s, phone, "cla373-menu-back-\(group.rawValue)")
        }
    }
}
