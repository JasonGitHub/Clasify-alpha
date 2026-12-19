import Foundation

/// Way A, PR 4 (plan builder2/reads-off-main/pr4-plan.md): a library read's result lands off the
/// main thread. The same `reduce` runs on a copy of the state on a background task, and the copy
/// builds its album lists there. Back on the main actor, the store takes the copy only when no
/// write of the state came since the copy was taken; else it sends the result as before.
struct Prepared: Sendable {
    let state: AppState
    let effects: [Effect]
    /// Tests: whether the reduce ran on the main thread.
    let onMain: Bool

    static func onMainThread() -> Bool { Thread.isMainThread }
}

extension Store {
    /// The case names of this many last writes are kept, for the log line of a copy not used.
    static let writesKept = 16

    /// A write of the state (`sendNow`, the library writer): `name` is its case name (log only).
    func wrote(_ name: String) {
        writes &+= 1
        lastWrites[writes % Self.writesKept] = name
    }

    /// The case name of the first write after write number `mark`, or "" when not kept.
    func firstWrite(after mark: Int) -> String {
        writes - mark <= Self.writesKept ? lastWrites[(mark + 1) % Self.writesKept] : ""
    }

    /// Sends `action` (a read result) prepared off the main thread. `valid` is asked after the
    /// copy is made: false drops the result, as the caller's own guard did before it.
    func sendPrepared(_ action: Action, valid: @MainActor () -> Bool = { true }) async {
        let start = ContinuousClock.now
        let (prepared, mark) = await prepare(action)
        afterPrepare?(action, 1)
        guard valid() else { return }
        land(action, prepared, since: mark, start: start)
    }

    /// The copy: the state now, reduced by `action` off the main thread, with its lists built;
    /// and the write number it was taken at.
    func prepare(_ action: Action) async -> (Prepared, Int) {
        let snapshot = state, mark = writes
        var copied = self.env
        let moves = copied.artMoves()  // read on the main actor, where the app's closure must run
        copied.artMoves = { moves }
        let env2 = copied
        let fade = AppState.firstRunFadeOn  // a test's override: a detached task does not inherit it
        let prepared = await Task.detached(priority: .userInitiated) {
            AppState.$firstRunFadeOn.withValue(fade) {
                var copy = snapshot
                let effects = reduce(&copy, action, env2)
                copy.warmLists()
                return Prepared(state: copy, effects: effects, onMain: Prepared.onMainThread())
            }
        }.value
        return (prepared, mark)
    }

    /// Sends `action` with the copy when no write came since `mark`, else as before.
    func land(_ action: Action, _ prepared: Prepared, since mark: Int, start: ContinuousClock.Instant = .now) {
        let used = writes == mark
        if playLog.isOn {  // fixed words, the case names and ms only
            let ms = ReadSteps.text(ReadSteps.ms(ContinuousClock.now - start))
            let how = used ? "used" : "sent again, \(writes - mark) writes meanwhile, first \(firstWrite(after: mark))"
            playLog.add("read prepared: \(Self.caseName(action)) \(ms) ms off main, \(how)")
        }
        send(action, prepared: used ? prepared : nil)
    }
}

extension AppState {
    /// Way A, PR 4: builds the album lists that the screens ask for after a read lands (the
    /// 143 and 145 logs: albums, cover flow, library joins, art pool, artist rows), so they are in
    /// the cache before the first frame. Each is a memo of `albumLists`; a list input's setter puts
    /// in a new cache, so a memo built here is the one the live state would build.
    func warmLists() {
        _ = albums
        _ = coverFlowAlbums
        _ = coverFlowIndex
        _ = libraryJoins
        _ = artPool
        _ = artistRows
    }
}
