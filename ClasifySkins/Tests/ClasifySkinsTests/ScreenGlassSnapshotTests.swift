import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// The iPhone's White look (CLA-227; Dark Mode Off): the screens' background is #ffffff -> #f0f1f3,
/// not the Mac's Blue #f4f8fb -> #d6e2ec. Pictures at Pro Max size for
/// Designer 2's MATCH: `phone-pro-max-white-<screen>.png`. The main menu also comes with its
/// list pane kept Blue (`-pane-blue`), the open point for Jason.
extension PocketSnapshotTests {
    /// The background's color `units` above the screen's bottom, `x` units from its left edge.
    func glassColor(_ shot: Snapshot, _ phone: Phone, x: CGFloat, up units: CGFloat) -> (r: Int, g: Int, b: Int) {
        let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
        return shot.rgb(Int(look.screen.minX + x * look.scale), Int(look.screen.maxY - units * look.scale))
    }

    func isWhiteGlass(_ c: (r: Int, g: Int, b: Int)) -> Bool { c.r > 232 && c.b - c.r < 8 }
    func isBlueGlass(_ c: (r: Int, g: Int, b: Int)) -> Bool { c.b - c.r > 14 }

}
