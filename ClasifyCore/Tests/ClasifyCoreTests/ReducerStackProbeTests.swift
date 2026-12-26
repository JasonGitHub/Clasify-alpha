import Testing
@testable import ClasifyCore

/// Stack plan Way B, step 1 (CTO OK 05:27 JST 12-23): which single actions make `reduce` deep.
/// `ReducerStackTests.script` prints only its total (CLA-350). This replays the same script,
/// plus the inner unfold (#1179), and measures each action alone on the guard's own 1 MB
/// thread, from the state just before it. It prints the deepest ones and a floor (a `.tick` on
/// the main menu), and sets no limit: the guards keep the limits. Test code only.
@Suite struct ReducerStackProbeTests {
    /// One action of the script, with the state before it and its clock.
    struct Step {
        let name: String
        let state: AppState
        let action: Action
        let now: Double
    }

    /// Sends `actions` to `s` as `send` does, and keeps each one with the state before it.
    static func record(_ steps: inout [Step], _ s: inout AppState, _ actions: Action..., now: Double = 100) {
        for action in actions {
            steps.append(Step(name: label(action), state: s, action: action, now: now))
            send(&s, action, now: now)
        }
    }

    /// The action's case name and short arguments, at most 48 characters.
    static func label(_ action: Action) -> String {
        let text = "\(action)"
        return text.count > 48 ? String(text.prefix(45)) + "..." : text
    }

    /// `ReducerStackTests.script` and `coverFlow`, step by step, then the inner unfold.
    static func steps() -> [Step] {
        var steps: [Step] = []
        let main = mainMenu()
        for row in 0..<main.rows(for: main.top).count {
            var s = main
            record(&steps, &s, .wheel(row), .select, .menu)
        }
        var s = playing()
        record(&steps, &s, .play, .next, .prev, .wheel(2), .select, .menu, .select, .tick)
        record(&steps, &s, .holdHome)
        var shuffle = mainMenu()
        let row = shuffle.rows(for: shuffle.top).firstIndex(of: .shuffleSongs) ?? 0
        record(&steps, &shuffle, .wheel(row), .select, .tracksLoaded(token: 1, playlist: Playlist.likedSongsID, tracks: liked.tracks))
        var flow = withCoverFlow(tenAlbums)
        flow.platform = .phone
        record(&steps, &flow, .select, now: 150)
        record(&steps, &flow, .flowDrag(travel: 0), .flowDrag(travel: 2.3), .flowLift(velocity: -1), now: 160)
        record(&steps, &flow, .flowTap(index: flow.top.sel), now: 161)
        record(&steps, &flow, .menu, now: 162)
        record(&steps, &flow, .flowDrag(travel: 0), .flowDrag(travel: -0.5), .flowLift(velocity: 12), .menu, now: 170)
        var launch = afterSetup()
        record(&steps, &launch, .launch, .tick, .tick)
        var wide = InnerAlbumsTests.apple()
        record(&steps, &wide, .screenShape(.wide))
        return steps
    }

    /// The stack one step uses alone, on the guard's thread.
    static func used(_ step: Step) -> Int {
        let env = Dependencies(now: { step.now }, random: { _ in 0 })
        return ReducerStackTests.highWater { var copy = step.state; _ = reduce(&copy, step.action, env) }
    }

    @Test func eachActionsStackIsPrinted() {
        let steps = Self.steps()
        let measured = steps.map { (name: $0.name, used: Self.used($0)) }
        #expect(measured.allSatisfy { $0.used > 0 })
        var floor = mainMenu()
        floor.stack = [Frame(screen: .main)]
        let tick = Self.used(Step(name: "tick", state: floor, action: .tick, now: 100))
        print("Way B probe, floor (.tick on the main menu): \(tick / 1024) KB")
        for (rank, m) in measured.sorted(by: { $0.used > $1.used }).prefix(12).enumerated() {
            print("Way B probe, #\(rank + 1): \(m.used / 1024) KB, \(m.name)")
        }
        print("Way B probe, \(steps.count) steps measured")
    }
}
