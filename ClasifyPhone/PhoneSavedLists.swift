import ClasifyCore
import Foundation

/// Saved library lists, PR 3 (Jason "yes do this" 15:34 JST 12-19): keeps the library lists the
/// iPhone shows in one file in its Caches folder (`lists.json`, `SavedListsFile`), so the next
/// launch shows them at once and the launch reads then replace them (the store's part:
/// `.listsRemembered`). Read once at launch, off the main actor. Written by `SavedListWrites`'
/// rules: after a read answered, only when the lists changed, at most once a minute, and when
/// the app leaves the front. The lists are taken from the store on the main actor (value copies)
/// and built and written off it. A sign-out, a launch that ends signed out, and a new account
/// remove the file. The play log gets counts and times only.
@MainActor
final class PhoneSavedLists {
    private let file = SavedListsFile.inCaches()
    private var writes = SavedListWrites()
    /// The lists in the file now (read at launch, or written last): the build keeps the entries
    /// of lists with no whole answer in this launch from it.
    private var onDisk: SavedLists?
    /// A build runs off the main actor (one at a time).
    private var building = false
    /// The app left the front while a build ran: its lists go to disk at once.
    private var leftWhileBuilding = false
    /// The store's drop count already handled (`AppState.savedListsDropped`).
    private var dropsSeen = 0
    /// The account session seen last (`AppState.offlineSession`, which grows at each sign-out and
    /// account change). Codex on #1078: a change and its new sign-in can both fall between two
    /// beats, so the signed-in state alone can miss it.
    private var sessionSeen: Int?
    /// The account watch's base keys, kept in the file (CTO point 1).
    var accountKeys: () -> Set<String>? = { nil }

    /// Reads the file and gives its lists to the store, and its account keys to `seed`.
    /// Off (`Features.savedLists`, Jason 19:38 JST 12-19): the file is not read, and a file left
    /// by builds 142-143 is removed.
    func load(into store: Store, seed: @escaping @MainActor (Set<String>) -> Void) {
        guard let file else { return }
        guard store.state.savedListsUsed else {
            Task {
                if let line = await file.removeLeftOver() { PlayLog.shared.add(line) }
            }
            return
        }
        Task { [weak self, weak store] in
            let read = await file.read()
            PlayLog.shared.add(read.line)
            guard let self else { return }
            self.onDisk = read.lists
            self.writes.launchRead(read.lists)
            guard let lists = read.lists, let store else { return }
            if let keys = lists.accountKeys { seed(keys) }
            store.send(.listsRemembered(lists))
        }
    }

    /// The beat, and `leaving` when the app leaves the front.
    func update(from state: AppState, leaving: Bool = false) {
        guard file != nil, state.savedListsUsed else { return }
        if let seen = sessionSeen, seen != state.offlineSession {  // another session: that account's file goes
            run(writes.newAccount(), leaving: leaving)
        }
        sessionSeen = state.offlineSession
        if state.savedListsDropped > dropsSeen {  // the first library read was another account's
            dropsSeen = state.savedListsDropped
            run(writes.newAccount(), leaving: leaving)
        }
        if leaving && building { leftWhileBuilding = true }
        let now = Dependencies.live.now()
        run(writes.step(signedIn: state.signedIn, readAt: state.readAt, now: now, leaving: leaving,
                        loginChecked: !state.restoring), state: state, leaving: leaving)
    }

    private func run(_ step: SavedListWrites.Step, state: AppState? = nil, leaving: Bool) {
        guard let file else { return }
        switch step {
        case .none: break
        case .build(generation: let generation):
            guard let state else { return }
            if building { writes.buildLater(); return }  // the next look after it builds again
            build(state, generation: generation, leaving: leaving)
        case .write(let lists):
            onDisk = lists
            Task {
                let line = await file.write(lists)
                PlayLog.shared.add(line)
            }
        case .remove(let why):
            onDisk = nil
            Task {
                let line = await file.remove(why)
                PlayLog.shared.add(line)
            }
        }
    }

    /// Takes the lists on the main actor, builds off it, then gives them back to the rules.
    private func build(_ state: AppState, generation: Int, leaving: Bool) {
        building = true
        let taken = ContinuousClock.now
        let snapshot = state.savedListsSnapshot(keys: accountKeys())
        let takeMs = PlayLog.ms(since: taken)
        let old = onDisk
        Task { [weak self] in
            let (lists, buildMs) = await Task.detached(priority: .utility) {
                let started = ContinuousClock.now
                let lists = snapshot.build(old: old)
                return (lists, PlayLog.ms(since: started))
            }.value
            guard let self else { return }
            PlayLog.shared.add("saved lists: built \(lists.readCount) of \(lists.listCount) lists, \(lists.songCount) songs, "
                + "taken on main \(takeMs) ms, built off main \(buildMs) ms")
            self.building = false
            let leaving = leaving || self.leftWhileBuilding
            self.leftWhileBuilding = false
            self.run(self.writes.built(lists, generation: generation, now: Dependencies.live.now(), leaving: leaving),
                     leaving: leaving)
        }
    }
}
