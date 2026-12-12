import ActivityKit
import AppIntents
import ClasifySkins
import SwiftUI

/// CLA-224: the lock screen card's Live Activity. The app starts, updates and ends it
/// (`PhoneLockActivity`); the "myPod Lock" extension draws it. This file is in both targets,
/// so the two agree on the type. Its state is the card's content, under ActivityKit's 4 KB.
struct LockActivityAttributes: ActivityAttributes {
    typealias ContentState = LockCardContent
}

/// CLA-224: the card's back, play/pause and next keys. A Live Activity intent runs in the app's
/// process (iOS starts the app in the background if it must), where the app sets `press`.
@MainActor enum LockKeys {
    static var press: ((LockCard.Key) -> Void)?
}

struct LockPrevIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Previous"
    @MainActor func perform() async throws -> some IntentResult {
        LockKeys.press?(.prev)
        return .result()
    }
}

struct LockPlayPauseIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Play or Pause"
    @MainActor func perform() async throws -> some IntentResult {
        LockKeys.press?(.playPause)
        return .result()
    }
}

struct LockNextIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Next"
    @MainActor func perform() async throws -> some IntentResult {
        LockKeys.press?(.next)
        return .result()
    }
}

extension LockCard {
    /// The card with back, play/pause and next as intent buttons. MENU, the center and the
    /// screen are not buttons: a tap there opens myPod, as a tap on any Live Activity does.
    static func live(_ content: LockCardContent) -> LockCard {
        LockCard(content: content) { key, label in
            switch key {
            case .prev: return AnyView(Button(intent: LockPrevIntent()) { label }.buttonStyle(.plain))
            case .playPause: return AnyView(Button(intent: LockPlayPauseIntent()) { label }.buttonStyle(.plain))
            case .next: return AnyView(Button(intent: LockNextIntent()) { label }.buttonStyle(.plain))
            }
        }
    }
}
