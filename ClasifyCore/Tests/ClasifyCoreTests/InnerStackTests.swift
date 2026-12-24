import Testing
@testable import ClasifyCore

/// #1179: the macOS test run crashed (SIGBUS, a stack overflow on a 512 KB test thread) after
/// the inner screen came in. The deepest `reduce` call measured was the unfold
/// (`.screenShape(.wide)`, 347 KB on Linux CI, where `ReducerStackTests`'s script uses 292 KB),
/// through `applySession`'s large debug frame. These calls must stay under the same limit as
/// `ReducerStackTests.reduceUsesLessStackThanATestThreadHas` (400 KB on macOS; Linux prints only).
@Suite struct InnerStackTests {
    static func used(_ s: AppState, _ action: Action) -> Int {
        let env = Dependencies(now: { 100 }, random: { _ in 0 })
        return ReducerStackTests.highWater { var copy = s; _ = reduce(&copy, action, env) }
    }

    @Test func theFoldAndTheInnerActionsUseLessStackThanATestThreadHas() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFoldAndTheInnerActionsUseLessStackThanATestThreadHas") }

        let wide = InnerAlbumsTests.wide()
        var open = wide
        send(&open, .flowTap(index: 0))
        let calls: [(String, AppState, Action)] = [
            ("unfold", InnerAlbumsTests.apple(), .screenShape(.wide)),
            ("fold", open, .screenShape(.short)),
            ("tap", wide, .flowTap(index: 0)),
            ("page drag", open, .pageDrag(progress: 0.7)),
            ("bar play", wide, .barPlay),
        ]
        for (name, s, action) in calls {
            let used = Self.used(s, action)
            print("#1179 inner stack high-water, \(name): \(used / 1024) KB")
            #expect(used > 0)
            #if canImport(Darwin)
            #expect(used < 400 * 1024, "\(name) used \(used / 1024) KB of stack (limit 400 KB); a macOS test thread has 512 KB")
            #endif
        }
    }
}
