import Testing
@testable import ClasifyCore

// CLA-350 TEMPORARY diagnostic, not for merge: where the stack goes, frame by frame.
@Suite struct ZZStackDiagTests {
    static let e = Dependencies(now: { 100 }, random: { _ in 0 })

    static func hw(_ name: String, _ body: @escaping () -> Void) {
        let kb = Double(ReducerStackTests.highWater(body)) / 1024
        print("DIAG \(name): \(String(format: "%.1f", kb)) KB")
    }

    static func chain(_ name: String, _ state: AppState, _ action: Action, _ group: @escaping (inout ReducerRun) -> Void) {
        hw("\(name) reduce") { var s = state; reduce(&s, action, e) }
        hw("\(name) run") { var r = ReducerRun(state, action, e); _ = r.run() }
        hw("\(name) apply") { var r = ReducerRun(state, action, e); r.apply() }
        hw("\(name) group") { var r = ReducerRun(state, action, e); group(&r) }
        hw("\(name) empty") { let r = ReducerRun(state, action, e); _ = r.now }
    }

    @Test func diag() { Self.all() }
    static func all() {
        hw("whole script") { ReducerStackTests.script() }
        hw("main rows") {
            let main = mainMenu()
            for row in 0..<main.rows(for: main.top).count { var s = main; send(&s, .wheel(row), .select, .menu) }
        }
        hw("playing buttons") { var s = playing(); send(&s, .play, .next, .prev, .wheel(2), .select, .menu, .select, .tick) }
        hw("holdHome") { var s = playing(); send(&s, .select, .holdHome) }
        hw("shuffle") {
            var s = mainMenu()
            let row = s.rows(for: s.top).firstIndex(of: .shuffleSongs) ?? 0
            send(&s, .wheel(row), .select, .tracksLoaded(token: 1, playlist: Playlist.likedSongsID, tracks: liked.tracks))
        }
        hw("cover flow") { _ = ReducerStackTests.coverFlow() }
        hw("launch") { var s = afterSetup(); send(&s, .launch, .tick, .tick) }
        chain("select main", mainMenu(), .select) { $0.applySelect() }
        chain("menu playing", playing(), .menu) { $0.applyButtons() }
        chain("tick playing", playing(), .tick) { $0.applyPlayback() }
        chain("launch", afterSetup(), .launch) { $0.applySession() }
        hw("nothing") {}
    }
}
