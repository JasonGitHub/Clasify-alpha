import Testing
@testable import ClasifyCore

/// Trial only (not for merge): the stack of one `reduce` call per inner action, on a 1 MB thread.
@Suite struct InnerStackProbe2 {
    @Test func eachInnerActionsStack() {
        let env = Dependencies(now: { 100 }, random: { _ in 0 })
        let apple = InnerAlbumsTests.apple()
        let wide = InnerAlbumsTests.wide()
        var open = wide
        _ = reduce(&open, .flowTap(index: 0), env)
        func probe(_ name: String, _ s: AppState, _ a: Action) {
            let used = ReducerStackTests.highWater { var c = s; _ = reduce(&c, a, env) }
            print("PROBE2 \(used / 1024) KB \(name)")
        }
        probe("apple screenShape wide", apple, .screenShape(.wide))
        probe("wide flowTap 0", wide, .flowTap(index: 0))
        probe("wide flowTap 3", wide, .flowTap(index: 3))
        probe("wide flowDrag", wide, .flowDrag(travel: 1))
        probe("wide tick", wide, .tick)
        probe("wide wheel (dropped)", wide, .wheel(1))
        probe("wide barPlay", wide, .barPlay)
        probe("wide barSongTap", wide, .barSongTap)
        probe("wide screenShape short", wide, .screenShape(.short))
        probe("open pageDrag", open, .pageDrag(progress: 0.7))
        probe("open pageLift", open, .pageLift(velocity: 0))
        probe("open albumClose", open, .albumClose)
        probe("open songTap", open, .songTap(row: 0))
        probe("apple tick", apple, .tick)
        probe("apple wheel", apple, .wheel(1))
        let fresh = InnerAlbumsTests.apple()
        print("PROBE2 \(ReducerStackTests.highWater { _ = fresh.coverFlowAlbums } / 1024) KB coverFlowAlbums cold")
        print("PROBE2 \(ReducerStackTests.highWater { _ = InnerAlbumsTests.apple().innerLook } / 1024) KB innerLook cold")
        print("PROBE2 \(ReducerStackTests.highWater { _ = InnerAlbumsTests.apple() } / 1024) KB apple()")
    }
}
