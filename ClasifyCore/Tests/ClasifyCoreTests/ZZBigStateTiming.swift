import Testing
@testable import ClasifyCore

// CLA-350 TEMPORARY timing, not for merge: a big state, actions that write big arrays.
@Suite struct ZZBigStateTiming {
    static let big = (0..<5000).map {
        Track(id: "b\($0)", title: "b\($0)", artist: "x", duration: 200, album: Album(id: "spotify:album:\($0 % 584)", name: "A\($0 % 584)"))
    }
    static func bigPlaying() -> AppState {
        var s = mainMenu()
        let info = Playlist(id: "focus", name: "Focus", tracks: [], trackCount: 5000)
        let liked765 = Playlist(id: Playlist.likedSongsID, name: "Liked Songs", tracks: Array(big.prefix(765)))
        send(&s, .wheel(1), .select, .playlistsLoaded(token: 1, playlists: [info]), .select, .tracksLoaded(token: 2, playlist: "focus", tracks: big))
        s.library.append(liked765)
        send(&s, .wheel(10), .select)
        return s
    }

    static func time(_ name: String, _ n: Int, _ state: AppState, _ action: (Int) -> Action) {
        var s = state
        let e = Dependencies(now: { 100 }, random: { _ in 0 })
        let clock = ContinuousClock()
        let t = clock.measure { for i in 0..<n { _ = reduce(&s, action(i), e) } }
        let us = Double(t.components.seconds) * 1e6 + Double(t.components.attoseconds) / 1e12
        print("BIG \(name): \(n)x, \(String(format: "%.1f", us / Double(n))) us each")
    }

    @Test func timing() {
        let s = Self.bigPlaying()
        print("BIG state: current \(s.current != nil), list rows \(s.library.map(\.tracks.count))")
        for round in 1...3 {
            print("BIG round \(round)")
            Self.time("tick", 2000, s) { _ in .tick }
            Self.time("next", 300, s) { _ in .next }
            Self.time("wheel on Now Playing", 1000, s) { i in .wheel(i % 2 == 0 ? 1 : -1) }
            var list = s; send(&list, .menu)
            Self.time("wheel on the 5,000 list", 1000, list) { i in .wheel(i % 2 == 0 ? 1 : -1) }
            Self.time("tracksRefreshed 5,000", 50, s) { _ in .tracksRefreshed(playlist: "focus", tracks: Self.big) }
        }
        let kb = ReducerStackTests.highWater {
            var b = Self.bigPlaying()
            send(&b, .play, .next, .prev, .wheel(2), .select, .menu, .select, .tick, .holdHome)
        } / 1024
        print("BIG stack high-water: \(kb) KB")
    }
}
