import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-328 (Jason, build 93): at the end of the middle cover's flight from Cover Flow to Now
/// Playing, Now Playing's cover showed lighter for about 4 frames. It was inside the layer that
/// fades in with the text, and that fade can end after the landing. Now, from the covers, the
/// cover is a layer of its own that does not fade; the text, the mark, the icons and the bottom
/// row still fade in as before. The fade's timing itself cannot be drawn by `ImageRenderer`.
extension PocketSnapshotTests {

    /// The two layers over each other draw the same Now Playing as the one layer, on the Mac and
    /// on the phone, and the cover layer has the cover and nothing else.
}
