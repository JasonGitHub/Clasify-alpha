import CoreGraphics
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-142: the device window's first place, with no saved frame.
struct FirstWindowPlaceTests {
    /// `DeviceWindow.margin` and the device window's size (the 366 x 613 device and that margin).
    let margin = EdgeInsets(top: 5, leading: 60, bottom: 90, trailing: 60)
    let window = CGSize(width: 486, height: 708)

    /// Jason's screen: 1710 x 1107 pt, the menu bar 37 pt. The device's center is at the visible
    /// area's center, not 207 pt left and 100 pt low as in build 330.

    /// A display whose visible area does not start at 0 (a second screen, a Dock on the left).

    /// A small screen: the window stays inside the visible area.
}
