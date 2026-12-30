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

    /// "While Playing" fits the row beside "Stay On" (CLA-373: was "Screen On"), with room to spare: the label (13 pt
    /// bold), the 6-unit gap, the value (12 pt bold), the 9-unit lead and the 14-unit end (a
    /// list that scrolls) stay inside the 300-unit screen, so the name never fades or scrolls.
}
