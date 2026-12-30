import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-408, the rule "only the five parts change" (plan section 5), part 2: the shell, the center
/// button, the wheel, its marks and the border may change; the screen, the album screen, the lock
/// card and Screen On's dark look do not. Each test also shows that its compare can fail.
extension PocketSnapshotTests {
    /// The screens compared. Settings and About name the build in a row (the Body menu), so they
    /// are compared with the same words: one state, and only the parts change (`buildWords`).
    var buildScreens: [(name: String, state: AppState)] {
        [
            ("main", darkModePhone(sel: 1)),
            ("now", darkModePhone([.now])),
            ("cover-flow", darkModePhone([.coverFlow], sel: 2)),
            ("settings", darkModePhone([.settings], sel: 1)),
            ("wheel", darkModePhone([.settings, .settingsGroup(.wheel)])),
            ("about", darkModePhone([.settings, .about])),
        ]
    }

    static let buildWords: Set<String> = ["settings", "about"]
    static let otherBuilds = BodyBuild.allCases.filter { $0 != .invisible }


    /// The small screens, on the main menu, and Hello after its opening on every phone.

    /// The Duo's inner display and a phone on its side show no device: the album screen is the same.

    /// The lock card and the Always-On screen draw from this content only.

    /// Screen On's dark look is the screen's: the shell, the border and the wheel stay lit.
}
