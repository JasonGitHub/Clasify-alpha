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
    /// CLA-274: a media library change notice came since the last check.
    private var libraryChanged = false
    /// CLA-274: the playlists read again after a library change, at most once per 30 s.
    private var reread = LibrarySyncReread()
    private var rereadLater: Task<Void, Never>?
    private let clock = ContinuousClock()
    private let started = ContinuousClock.now
    private var updates: Task<Void, Never>?
    private var observer: (any NSObjectProtocol)?
    /// Saved lists PR 3 (CTO point 1): the base came from the saved lists file, so the first
    /// check runs at once after the login check, not after `settle`.
    private var seeded = false
    /// The base keys, kept in the saved lists file for the next launch.
    var baseKeys: Set<String>? { keys }
    /// CLA-365 PR B: runs on each media library change notice (a download is one).
    var onLibraryChange: (() -> Void)?
    /// A library sync can send many notices at once: one check, this long after the last one.
    static let settle = Duration.seconds(2)
    /// Saved lists PR 3: with a base from the file, the wait while the login check runs.
    static let seededWait = Duration.milliseconds(200)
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
            MainActor.assumeIsolated {
                self?.libraryChanged = true  // CLA-274
                self?.noticeLibraryChange()
                self?.onLibraryChange?()  // CLA-365 PR B: the downloaded set reads again
            }
        }
    }

    /// CLA-321 (log only): when the last library change notice came.
    private var lastLibraryChange: ContinuousClock.Instant?

    /// CLA-321 (log only): the notice's line says how long after the last one it came, and when
    /// the library itself last changed.
    private func noticeLibraryChange() {
        let since = lastLibraryChange.map { PlayLog.ms(since: $0) }
        lastLibraryChange = .now
        let changedAt = MPMediaLibrary.default().lastModifiedDate
        let modified = Int((Date.now.timeIntervalSince(changedAt) * 1000).rounded())
        notice(AudioLogLines.libraryChanged(sinceLastMs: since, modifiedAgoMs: modified)
            + ", " + LibraryChangeLine.sincePlay(modified: changedAt, lastPlaying: AppleMusicReads.lastPlayingAt))  // repeat work (log only)
    }

    /// Saved lists PR 3: the saved lists file's keys become the base when there is none yet, and
    /// the check runs at once. A new account then sends `.accountChanged` (the file's lists go)
    /// after one keys read, not only after the first full library read. Counts only in the log.
    func seed(_ saved: Set<String>) {
        guard keys == nil, !saved.isEmpty else { return }
        keys = saved
        seeded = true
        PlayLog.shared.add("account watch: base from the saved lists, keys \(saved.count)")
        schedule(after: .zero)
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
        if seeded { wait = min(wait, Self.seededWait) }  // saved lists: the first check stays soon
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
        if state.restoring { return schedule(after: seeded ? Self.seededWait : Self.settle) }
        // Signed out: no base, so a later sign in starts a new one.
        seeded = false
        guard state.signedIn, state.service == .appleMusic else {
            keys = nil
            emptyBefore = false
            secondReadAt = nil
            libraryChanged = false
            reread.reset()
            rereadLater?.cancel()
            rereadLater = nil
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
        rereadAfterChange(result)  // CLA-274
        if result.isNewAccount {
            reread.reset()
            rereadLater?.cancel()
            rereadLater = nil
            store.send(.accountChanged)
        }
        if emptyBefore { schedule(after: Self.emptyRecheck) }  // the second read
    }

    /// CLA-274: after a library change of the same account, the playlists read again: now, or
    /// at the end of the 30 s gap when one ran just before (a later change is not dropped).
    private func rereadAfterChange(_ result: AccountCheck) {
        let changed = libraryChanged
        libraryChanged = changed && LibrarySyncReread.keepsChange(result)  // an unsure check keeps it
        let now = seconds()
        switch reread.step(result, libraryChanged: changed, at: now) {
        case .none:
            return
        case .now:
            rereadNow()
        case .after(let wait):
            guard rereadLater == nil else { return }  // one waits already; it reads the newest library
            PlayLog.shared.add("library changed: playlists read again in \(Int(wait.rounded(.up))) s")
            rereadLater = Task { [weak self] in
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled else { return }
                self?.rereadLater = nil
                self?.rereadNow()
            }
        }
    }

    private func rereadNow() {
        let state = store.state
        guard state.signedIn, state.service == .appleMusic, !state.restoring else { return }
        reread.ran(at: seconds())
        PlayLog.shared.add("library changed: playlists read again")
        library.libraryChanged()
        store.send(.libraryStale)  // the open list and Playlists read again in place
    }

    private func seconds() -> Double {
        let d = started.duration(to: clock.now).components
        return Double(d.seconds) + Double(d.attoseconds) / 1e18
    }
}
