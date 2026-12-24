/// #1292 (log only): one play log line each time a Can't Reach look first shows: on the front
/// list (`Frame.error`), on the Duo's album screen (`InnerLook.cantReach`), on the Duo's song
/// page (`InnerPageLook.cantReach`), or as a toast ("Can’t reach" and the service). The line
/// names the screen, the reason (the read failed, or the 10 s load limit cut it with no
/// network), the network path, and whether the library is the real one or a fake one (the
/// Simulator's). Fixed words only: no names, no IDs.
public struct CantReachLog: Sendable {
    /// What showed on the last beat, by read token (memory only, never in a line).
    private var showing: Set<String> = []

    public init() {}

    /// The lines for the Can't Reach looks that show now and did not on the last call.
    /// `fake`: the library is a fake one (the Simulator's walk or hand mode).
    public mutating func lines(for state: AppState, now: Double, fake: Bool) -> [String] {
        var shown: [(key: String, line: String)] = []
        let path = state.offlineBox.value.path.map { $0 ? "yes" : "no" } ?? "not known"
        func line(_ screen: String, cut: Bool) -> String {
            "cant reach: \(screen), \(cut ? "10 s cut" : "read failed"), network path \(path), library \(fake ? "fake" : "real")"
        }
        // Codex on #1350: the front list and the toasts show only while the Duo's inner screen
        // does not (`PocketSkin.face`); hidden, they are not showing.
        let front = !state.innerShows
        if front, state.top.error {
            let cut = state.offlineBox.value.cut.map { $0.depth == state.stack.count && $0.token == state.top.token } ?? false
            shown.append(("front:\(state.stack.count):\(state.top.token)", line("front list", cut: cut)))
        }
        if state.innerLook == .cantReach, let load = state.inner.load {
            shown.append(("albums:\(load.token)", line("Duo albums", cut: load.cut)))
        }
        if state.inner.open, state.innerPage == .cantReach, let read = state.inner.songs {
            shown.append(("page:\(read.token)", line("Duo song page", cut: read.cut)))
        }
        // Codex on #1350, round 2: on the inner screen a toast shows in the bar (`innerToast`).
        if front || state.innerToast != nil, state.toastUntil > now, state.toast == "Can’t reach \(state.words.service)" {
            shown.append(("toast:\(state.toastUntil)", line("toast", cut: false)))
        }
        let keys = Set(shown.map(\.key))
        defer { showing = keys }
        return shown.filter { !showing.contains($0.key) }.map(\.line)
    }
}
