import ClasifyAppleMusic
import ClasifyCore
import Foundation
import MediaPlayer
// MusicKit's types are not all Sendable; this file uses them only on the main actor.
@preconcurrency import MusicKit

/// CLA-269 (Jason 22:50 JST 12-13): notices a change of the iPhone's Apple account while the
/// app runs. Three signals start a check: the media library's change notice, a MusicKit
/// subscription update, and the app coming back to the screen. A check reads the library's
/// keys and compares them with the last full read (`AccountCheck`). Only a new account (no
/// shared key, or empty twice) sends `.accountChanged`; each signal and each result writes one
/// play log line, with key counts only. Memory only.
@MainActor
final class PhoneAccountWatch {
    private let store: Store
    private let library: AppleMusicLibrary
    /// The keys of the last read that had keys, while signed in.
    private var keys: Set<String>?
    /// The last check read an empty library while `keys` had keys (`AccountCheck.emptyNow`).
    private var emptyBefore = false
    /// Then the second read comes no earlier than this, whatever signal comes (Codex on #782).
    private var secondReadAt: ContinuousClock.Instant?
    private var check: Task<Void, Never>?
    private var updates: Task<Void, Never>?
    private var observer: (any NSObjectProtocol)?
    /// A library sync can send many notices at once: one check, this long after the last one.
    static let settle = Duration.seconds(2)
    /// After one empty read, the second read comes this long after it.
    static let emptyRecheck = Duration.seconds(5)

    init(store: Store, library: AppleMusicLibrary) {
        self.store = store
        self.library = library
    }

    /// Starts the subscription updates and the first check (the base). The media library
    /// notices start with the first check that is signed in (`startLibraryNotices`).
    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await subscription in MusicSubscription.subscriptionUpdates {
                self?.notice("subscription update, canPlayCatalogContent \(subscription.canPlayCatalogContent)")
            }
        }
        notice("start")
    }

    /// The media library's change notices, once. Only when signed in, so music access is
    /// given: the watch must never be the reason for an access prompt.
    private func startLibraryNotices() {
        guard observer == nil else { return }
        MPMediaLibrary.default().beginGeneratingLibraryChangeNotifications()
        observer = NotificationCenter.default.addObserver(forName: .MPMediaLibraryDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.notice("media library changed") }
        }
    }

    /// A signal: one log line, then a check after `settle`.
    func notice(_ signal: String) {
        PlayLog.shared.add("account watch: \(signal)")
        schedule()
    }

    /// One check after `settle`; a newer signal replaces a check that waits.
    private func schedule(after wait: Duration = settle) {
        check?.cancel()
        var wait = wait
        if let at = secondReadAt { wait = max(wait, at - ContinuousClock.now) }  // a signal never brings the second empty read closer
        check = Task { [weak self] in
            try? await Task.sleep(for: wait)
            guard !Task.isCancelled else { return }
            await self?.compare()
        }
    }

    private func compare() async {
        let state = store.state
        // A sign in that still runs (the launch's restore, or the one after `.accountChanged`):
        // the base stays, and the check runs again after it. So the check after an account
        // change compares the new account with itself: "same account", never a second change.
        if state.restoring { return schedule() }
        // Signed out: no base, so a later sign in starts a new one.
        guard state.signedIn, state.service == .appleMusic else {
            keys = nil
            emptyBefore = false
            secondReadAt = nil
            return
        }
        startLibraryNotices()
        let new = await library.accountKeys()
        guard !Task.isCancelled else { return }
        let result = AccountCheck(old: keys, new: new, emptyBefore: emptyBefore)
        // Counts only, never the IDs.
        PlayLog.shared.add("account watch: \(result.words), keys \(keys?.count ?? 0) -> \(new.map { "\($0.count)" } ?? "-")")
        emptyBefore = result == .emptyNow && !(keys ?? []).isEmpty
        secondReadAt = emptyBefore ? ContinuousClock.now + Self.emptyRecheck : nil
        if let new, !new.isEmpty { keys = new }  // an empty or failed read keeps the base
        if result == .emptyTwice { keys = nil }  // the empty library is the new base: its first keys are "first read"
        if result.isNewAccount { store.send(.accountChanged) }
        if emptyBefore { schedule(after: Self.emptyRecheck) }  // the second read
    }
}
