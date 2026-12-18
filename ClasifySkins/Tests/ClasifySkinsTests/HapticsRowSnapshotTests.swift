import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Designer 3's haptics test build spec (Jason 👍 00:48 JST 12-19): Settings › Wheel gets a
/// "Haptics" value row after Clicker, built as Clicker's row. Pictures for Designer 3's MATCH:
/// `phone-<pro-max|se>-haptics-<off|light|medium|strong>.png` (Haptics selected) and
/// `phone-<pro-max|se>-haptics-clicker.png` (Clicker selected, its row unchanged), 2x and `-1x`.
extension PocketSnapshotTests {
    @Test func theHapticsRowSaysItsLevelAndClickerStays() {
        var s = phoneLibrary()
        for level in HapticsLevel.allCases {
            s.haptics = level
            #expect(Labels.row(.haptics, on: .settingsGroup(.wheel), in: s) == Labels.RowText(label: "Haptics", value: level.rawValue))
        }
        s.clicker = true
        #expect(Labels.row(.clicker, on: .settingsGroup(.wheel), in: s) == Labels.RowText(label: "Clicker", value: "On"))
        s.clicker = false
        #expect(Labels.row(.clicker, on: .settingsGroup(.wheel), in: s) == Labels.RowText(label: "Clicker", value: "Off"))
    }

    @Test func hapticsPicturesForTheDesignCheck() throws {
        for phone in Self.phones where phone.name != "16" {
            var s = phoneLibrary()
            s.stack = [Frame(screen: .main), Frame(screen: .settings), Frame(screen: .settingsGroup(.wheel))]
            #expect(s.rows(for: s.top) == [.wheelColor, .clicker, .haptics])
            s.top.sel = try #require(s.rows(for: s.top).firstIndex(of: .haptics))
            for level in HapticsLevel.allCases {
                s.haptics = level
                for scale in [2, 1] {
                    _ = try renderDark(s, phone, "haptics-\(level.rawValue.lowercased())", artwork: .none, scale: scale)
                }
            }
            s.haptics = .light
            s.top.sel = try #require(s.rows(for: s.top).firstIndex(of: .clicker))
            for scale in [2, 1] {
                _ = try renderDark(s, phone, "haptics-clicker", artwork: .none, scale: scale)
            }
        }
    }
}
