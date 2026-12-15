import Testing
@testable import ClasifyCore

// TEMPORARY timing, not for merge: the same cases with the core built with -O.
@Suite struct ZZRowsTiming2 {
    @Test func albumsAndSongs() {
        let base = ZZRowsTiming.bigList()
        let e = Dependencies(now: { 100 }, random: { _ in 0 })
        var albumsState = base
        albumsState.stack = [Frame(screen: .main), Frame(screen: .albums)]
        for round in 1...3 {
            var i = 0
            var c = albumsState
            let albumsTick = ZZRowsTiming.us(1000) { _ = reduce(&c, .tick, e) }
            var d = albumsState
            let albumsWheel = ZZRowsTiming.us(1000) { i += 1; _ = reduce(&d, .wheel(i % 2 == 0 ? 1 : -1), e) }
            var sink = 0
            let half = ZZRowsTiming.us(1000) { sink &+= albumsState.halfRow == nil ? 0 : 1 }
            let albumRows = ZZRowsTiming.us(1000) { sink &+= albumsState.rows(for: albumsState.top).count }
            var p = base
            let position = ZZRowsTiming.us(1000) { i += 1; _ = reduce(&p, .position(Double(i % 100), generation: p.playGen), e) }
            print("ROWS2 round \(round): albums tick \(String(format: "%.1f", albumsTick)) wheel \(String(format: "%.1f", albumsWheel)) halfRow \(String(format: "%.1f", half)) rows(584) \(String(format: "%.1f", albumRows)) | 5,000 list .position \(String(format: "%.1f", position)) us [\(sink % 7)]")
        }
    }
}
