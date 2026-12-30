import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// The three color sets against the numbers of Designer 3's dark-mode-build-spec.md. Mac and White
/// are today's built values, so a view that moves to the palette draws what it drew before.
@MainActor @Suite struct PocketPaletteTests {
    typealias Hex = UInt32

    func color(_ hex: Hex, _ opacity: Double = 1) -> Color { Color(hex: hex, opacity: opacity) }

    func expect(_ fade: PocketPalette.Fade, _ stops: [(Double, Hex)], _ name: Comment) {
        #expect(fade.stops.map(\.location) == stops.map(\.0), name)
        #expect(fade.stops.map(\.color) == stops.map { color($0.1) }, name)
    }


    /// White differs from the Mac in the glass only.

    /// The Mac's set is what the views drew before the palette: their constants, or the numbers of
    /// the constants that the palette replaced.

    /// #1473: the letter's box, on the lists and on Cover Flow. White and the Mac have the built
    /// color. Dark has the toast's grey.





    /// The card's White and Blue sets are what `LockLook` draws today.

    /// Settings › Screen › Dark Mode shows its value, as the other rows do.
}
