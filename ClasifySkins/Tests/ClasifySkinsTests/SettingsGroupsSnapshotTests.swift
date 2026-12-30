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


    /// MENU from a group's list comes back to the top list with the group row selected. The
    /// picture: `phone-pro-max-cla373-menu-back-<group>.png`.
}
