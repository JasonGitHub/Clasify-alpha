import Synchronization

#if DEBUG
/// Reads off main, PR 1 (tests only, not in a release build): how many name keys a sort made
/// (`Album.SortKey.folds`), so a test can check that a sort folds each name once.
final class FoldCount: Sendable {
    private let count = Mutex(0)
    var value: Int { count.withLock { $0 } }
    func add() { count.withLock { $0 += 1 } }
}
#endif
