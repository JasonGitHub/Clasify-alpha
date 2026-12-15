import Testing
@testable import ClasifyCore

// TEMPORARY timing, not for merge: where a wheel step on a 5,000-song list spends its time.
@Suite struct ZZRowsTiming {
    static let big = (0..<5000).map {
        Track(id: "b\($0)", title: "b\($0)", artist: "x", duration: 200, album: Album(id: "spotify:album:\($0 % 584)", name: "A\($0 % 584)"))
    }
    static func bigList() -> AppState {
        var s = mainMenu()
        let info = Playlist(id: "focus", name: "Focus", tracks: [], trackCount: 5000)
        let liked765 = Playlist(id: Playlist.likedSongsID, name: "Liked Songs", tracks: Array(big.prefix(765)))
        send(&s, .wheel(1), .select, .playlistsLoaded(token: 1, playlists: [info]), .select, .tracksLoaded(token: 2, playlist: "focus", tracks: big))
        s.library.append(liked765)
        send(&s, .wheel(10), .select, .menu)
        return s
    }
    static func us(_ n: Int, _ body: () -> Void) -> Double {
        let t = ContinuousClock().measure { for _ in 0..<n { body() } }
        return (Double(t.components.seconds) * 1e6 + Double(t.components.attoseconds) / 1e12) / Double(n)
    }
    @Test func timing() {
        let base = Self.bigList()
        print("ROWS screen \(base.top.screen) sel \(base.top.sel) rows \(base.rows(for: base.top).count) half \(base.isHalf(base.top.screen))")
        let e = Dependencies(now: { 100 }, random: { _ in 0 })
        for round in 1...3 {
            var s = base
            var i = 0
            let wheel = Self.us(1000) { i += 1; _ = reduce(&s, .wheel(i % 2 == 0 ? 1 : -1), e) }
            var sink = 0
            let rows = Self.us(1000) { sink &+= base.rows(for: base.top).count }
            let tracks = Self.us(1000) { sink &+= base.tracks(in: "focus").count }
            let shown = Self.us(1000) { sink &+= base.shownRows }
            let half = Self.us(1000) { sink &+= base.halfRow == nil ? 0 : 1 }
            var t = base
            let tick = Self.us(1000) { _ = reduce(&t, .tick, e) }
            print("ROWS round \(round): wheel \(String(format: "%.1f", wheel)) us, rows(for:) \(String(format: "%.1f", rows)), tracks(in:) \(String(format: "%.1f", tracks)), shownRows \(String(format: "%.1f", shown)), halfRow \(String(format: "%.1f", half)), tick \(String(format: "%.1f", tick)) [\(sink % 7)]")
        }
    }
}
