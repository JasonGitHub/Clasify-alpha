import AppKit
import ClasifyCore
import Foundation
import SwiftUI
import Testing

@testable import ClasifySkins

/// The lock card in Dark Mode (Designer 3's dark-mode-build-spec.md, "Lock Screen card"; Jason's
/// build OK 20:59 JST 12-26). Pictures at 3x for the MATCH, Dark next to White:
/// `lock-dark-<phone>-<on|off>-<dark|white>-<cover>-<playing|paused>.png`.
extension PocketSnapshotTests {
    /// The card's colors as numbers. White and Blue are the values from before Dark Mode.

    /// Always-On, Dark: a black cover shows against the glass (Jason's OK 23:14 JST 12-26). `LockDim`
    /// makes black #191919; the first glass, #1b1c1d to #181818, hid it.

    /// "Dark" goes through the card's saved state and stays under ActivityKit's 4 KB, and a new look
    /// alone is a reason to send. (A card with "Blue" or with no look: `aLockStateWithNoScreenDecodes`.)

    /// The card gets the look from the core (`cardLook`). On Auto a change of the iPhone's look in
    /// the background waits until the app is in front (Jason "Card changes a little later").

}
