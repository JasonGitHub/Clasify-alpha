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
    /// CLA-240 step B: the sharp cover from the App Group file when it is there, else the thumbnail.
    static func live(_ content: LockCardContent) -> LockCard {
        LockCard(content: content, sharpCover: LockCoverFile.image(for: content)) { key, label in
            switch key {
            case .prev: return AnyView(Button(intent: LockPrevIntent()) { label }.buttonStyle(LockKeyStyle(key: key)))
            case .playPause: return AnyView(Button(intent: LockPlayPauseIntent()) { label }.buttonStyle(LockKeyStyle(key: key)))
            case .next: return AnyView(Button(intent: LockNextIntent()) { label }.buttonStyle(LockKeyStyle(key: key)))
            }
        }
    }
}

extension LockWatchCard {
    /// CLA-339: the watch card, its mark the play / pause intent (the lock card's ⏯ path). A
    /// double tap presses it; a slow watch tap shows the mark as pending until the next update.
    /// The thumbnail only: the App Group's sharp cover file is not documented on the watch.
    static func live(_ content: LockCardContent) -> LockWatchCard {
        LockWatchCard(content: content) { label in
            AnyView(Button(intent: LockPlayPauseIntent()) { label }
                .buttonStyle(LockMarkStyle())
                .handGestureShortcut(.primaryAction)
                .invalidatableContent())
        }
    }
}

/// CLA-339: the watch card's mark shows a black 12 % circle while it is held.
struct LockMarkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        LockWatchCard.markLook(configuration.label, pressed: configuration.isPressed)
    }
}

/// CLA-241: a lock card key shows the app's wheel press spot while it is held
/// (`LockCard.keyLook`). `.plain` showed no press. Whether a Live Activity redraws a custom
/// style while a finger is down is not in Apple's documentation: a hold on the phone is the proof.
struct LockKeyStyle: ButtonStyle {
    let key: LockCard.Key

    func makeBody(configuration: Configuration) -> some View {
        LockCard.keyLook(configuration.label, pressed: configuration.isPressed, at: key)
    }
}
