import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1167 (Jason's OK 02:59 JST 12-23, Designer 3's numbers): on the Duo's 4:3 outer screen
/// (225 high) "Music" has its middle at y 106 (same size), and the silk and the covers ride at
/// 0.74 of their heights; Hello's silk too. Only the short phone measures carry these numbers, so
/// the Mac (also 225 high) and the tall phones keep today's look.
extension FirstMusicSnapshotTests {

    /// The pen line on the Duo's outer screen at "You're all set" (no covers): ink 36 points
    /// higher than on the tall phone (word middle 106, not 142).
}

/// #1167: the song panel on the Duo's outer screen has the Mac's sizes (188, a 44 bar, rows of
/// 24), so Core's 6 panel rows (`panelRows`) fill it: with 20 songs and the last one selected, the
/// selected row is whole and ends at the panel's bottom, 9 points over the screen's bottom.
/// Pictures `duo-outer-panel-<n>.png` (3x) for 3, 6, 7 and 20 songs.
extension PocketSnapshotTests {

    func renderedBitmap(_ state: AppState, _ phone: Phone) throws -> NSBitmapImageRep {
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.animationTime, 1)
            .frame(width: phone.size.width, height: phone.size.height)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = 3
        return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
    }
}
