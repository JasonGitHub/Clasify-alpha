import Testing
@testable import ClasifyCore

// TEMPORARY timing, not for merge.
@Suite(.serialized) struct ZZRowsTiming2 {
    @Test func countAndHalf() {
        let base = ZZRowsTiming.bigList()
        let e = Dependencies(now: { 100 }, random: { _ in 0 })
        var albumsState = base
        albumsState.stack = [Frame(screen: .main), Frame(screen: .albums)]
        print("ROWS2 albums rows \(albumsState.rows(for: albumsState.top).count) half \(albumsState.isHalf(.albums)) count==rows \(base.rowCount(for: base.top) == base.rows(for: base.top).count) \(albumsState.rowCount(for: albumsState.top) == albumsState.rows(for: albumsState.top).count)")
        for round in 1...3 {
            var i = 0
            ProbeFlag.count = false
            var a = base
            let wheelBuild = ZZRowsTiming.us(1000) { i += 1; _ = reduce(&a, .wheel(i % 2 == 0 ? 1 : -1), e) }
            ProbeFlag.count = true
            var b = base
            let wheelCount = ZZRowsTiming.us(1000) { i += 1; _ = reduce(&b, .wheel(i % 2 == 0 ? 1 : -1), e) }
            ProbeFlag.count = false
            var c = albumsState
            let albumsTick = ZZRowsTiming.us(1000) { _ = reduce(&c, .tick, e) }
            var d = albumsState
            let albumsWheel = ZZRowsTiming.us(1000) { i += 1; _ = reduce(&d, .wheel(i % 2 == 0 ? 1 : -1), e) }
            var sink = 0
            let half = ZZRowsTiming.us(1000) { sink &+= albumsState.halfRow == nil ? 0 : 1 }
            let albumRows = ZZRowsTiming.us(1000) { sink &+= albumsState.rows(for: albumsState.top).count }
            print("ROWS2 round \(round): 5,000 wheel build \(String(format: "%.1f", wheelBuild)) count \(String(format: "%.1f", wheelCount)) | albums tick \(String(format: "%.1f", albumsTick)) wheel \(String(format: "%.1f", albumsWheel)) halfRow \(String(format: "%.1f", half)) rows \(String(format: "%.1f", albumRows)) [\(sink % 7)]")
        }
    }
}
