import ClasifyCore
import Testing

@testable import ClasifySkins

/// CLA-226 (Jason 21:31 JST 12-14): the iPhone's Settings "Keep Screen On" row, after Screen
/// and before Clicker, Off and On, selected. Real-size pictures (2x and 1x) of the SE and the
/// Pro Max for Designer 2's MATCH: `phone-<phone>-cla226-row-<off|on>.png` and `...-1x.png`.
extension PocketSnapshotTests {
    @Test func theKeepScreenOnRowShowsOffAndOn() throws {
        for phone in Self.phones where phone.name != "16" {
            var s = phoneLibrary()
            s.stack = [Frame(screen: .main), Frame(screen: .settings)]
            let row = try #require(s.rows(for: s.top).firstIndex(of: .keepScreenOn))
            s.top.sel = row
            for on in [false, true] {
                s.keepScreenOn = on
                #expect(Labels.row(.keepScreenOn, on: .settings, in: s)
                    == Labels.RowText(label: "Keep Screen On", value: on ? "On" : "Off"))
                let name = "cla226-row-" + (on ? "on" : "off")
                try renderPhone(s, phone, name)
                try savePhone1x(s, phone, name)
            }
        }
    }
}
