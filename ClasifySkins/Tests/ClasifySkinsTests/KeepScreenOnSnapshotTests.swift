import AppKit
import ClasifyCore
import Testing

@testable import ClasifySkins

/// CLA-226 (Jason 21:31 JST 12-14): the iPhone's Settings "Screen On" row, after Screen and
/// before Clicker. CLA-373: it is "Stay On", the last row of Settings › Screen. Jason 01:33 JST 12-15: the row was "Keep Screen On" with On / Off; now it is
/// "Screen On" with "While Playing" / "Off" (words only). Real-size pictures (2x and 1x) of the
/// SE and the Pro Max, both values, the row selected and not selected, for Designer 2's MATCH:
/// `phone-<phone>-cla226-row-<off|while-playing>-<selected|not-selected>.png` and `...-1x.png`.
extension PocketSnapshotTests {
    @Test func theScreenOnRowShowsWhilePlayingAndOff() throws {
        for phone in Self.phones where phone.name != "16" {
            var s = phoneLibrary()
            s.stack = [Frame(screen: .main), Frame(screen: .settings), Frame(screen: .settingsGroup(.screen))]  // CLA-373
            let row = try #require(s.rows(for: s.top).firstIndex(of: .keepScreenOn))
            for on in [false, true] {
                s.keepScreenOn = on
                #expect(Labels.row(.keepScreenOn, on: .settings, in: s)
                    == Labels.RowText(label: "Stay On", value: on ? "While Playing" : "Off"))  // CLA-373: was "Screen On"
                for selected in [true, false] {
                    s.top.sel = selected ? row : row - 1  // not selected: the Screen row over it is
                    let name = "cla226-row-" + (on ? "while-playing" : "off") + (selected ? "-selected" : "-not-selected")
                    try renderPhone(s, phone, name)
                    try savePhone1x(s, phone, name)
                }
            }
        }
    }

    /// "While Playing" fits the row beside "Stay On" (CLA-373: was "Screen On"), with room to spare: the label (13 pt
    /// bold), the 6-unit gap, the value (12 pt bold), the 9-unit lead and the 14-unit end (a
    /// list that scrolls) stay inside the 300-unit screen, so the name never fades or scrolls.
    @Test func whilePlayingFitsBesideStayOn() throws {
        func width(_ text: String, _ size: CGFloat) throws -> CGFloat {
            let font = try #require(NSFont(name: "HelveticaNeue-Bold", size: size))
            return (text as NSString).size(withAttributes: [.font: font]).width
        }
        let used = 9 + (try width("Stay On", 13)) + 6 + (try width("While Playing", 12)) + 14
        #expect(used < 300 - 40, "the row uses \(used) of 300 units")
    }
}
