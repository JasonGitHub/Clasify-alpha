import ClasifyCore
import Foundation

/// CLA-367 PR 3 (Jason 19:34 JST 12-17): keeps the songs' Apple Music cover IDs between
/// launches in one file in the Caches folder (`CoverIDFile`, beside the cover files), so after a
/// restart with no network the covers known before still show. Read once at launch, off the main
/// actor, as `.coverIDsRemembered`. Written off the main actor by `CoverIDWrites`' rules: after
/// a read answered, only when the table changed, at most once a minute, and when the app leaves
/// the front. A sign-out removes it. If iOS empties the Caches folder, the file and the cover
/// pictures go together: the next launch with no network shows empty covers, as before PR 3.
@MainActor
final class PhoneCoverIDs {
    private let file = CoverIDFile.inCaches()
    private var writes = CoverIDWrites()

    /// Reads the file and gives its table to the store. A sign-out during the read drops it.
    func load(into store: Store) {
        guard let file else { return }
        Task { [weak self, weak store] in
            let read = await file.read()
            PlayLog.shared.add(read.line)
            guard let self else { return }
            let table = self.writes.signedOutSinceStart ? nil : read.table
            self.writes.launchRead(table)  // also with no table: writes may start now
            if let table { store?.send(.coverIDsRemembered(table)) }
        }
    }

    /// The beat (`.rememberCovers`), and `leaving` when the app leaves the front.
    func update(from state: AppState, leaving: Bool = false) {
        guard let file else { return }
        switch writes.step(state, now: Dependencies.live.now(), leaving: leaving) {
        case .none: break
        case .write(let table):
            Task {
                let line = await file.write(table)
                PlayLog.shared.add(line)
            }
        case .remove:
            Task {
                let line = await file.remove()
                PlayLog.shared.add(line)
            }
        }
    }
}
