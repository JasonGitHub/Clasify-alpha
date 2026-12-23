#if SIM_WALK || (DEBUG && targetEnvironment(simulator))
import ClasifyCore
import Foundation

/// Hand test mode (Jason's OK 01:49 JST 12-24): the scheme "myPod iPhone (fake music)" runs the
/// app in the Simulator with the launch argument `-FakeMusic`. The store then gets this fake
/// library and a player that plays nothing but moves in real time, and the walk's generated
/// covers (`SimWalkCovers`). The person drives every screen; `SimWalkRun` does not run.
/// Only in a Debug build for the Simulator (or a `SIM_WALK` build): never on a device, never in
/// TestFlight (Release) or the store build (Store). The walk (`-SimWalk`) keeps its own data.
///
/// All names are made up. Albums have short and long names; "Ka" has one song, "Pell" has no
/// cover, and the first song of "Zu" is 20 s long, so a song end is quick to see.
@MainActor final class SimHandLibrary: Library {
    static let albumNames = [
        "Zu", "Q7", "Ilo", "Marrowfen", "Tinfoil Orchard", "Quellby Lane Sessions", "Velmora",
        "The Pocket Sundial Recordings, Part One", "Brannik", "Ostra Vell", "Lumo Lumo",
        "Fennick and the Paper Kites of Upper Wendale (Hand Test Long Title Edition)", "Hollin",
        "Saffra Grey", "Nebbit", "Twelve Copper Ottermills", "Dunmorrow", "Wisp & Wren of Calder Fell",
        "Yarrowby", "Pell", "Ka", "Ombrel", "Glimmerhusk", "Tessaly North", "Vo",
        "Kettleburn Radio Hour, Vol. 2", "Arlo Quince", "Mistlefen", "Rundle", "Sorrel Junction",
    ]
    static let artistNames = [
        "Odo", "The Brannik Four", "Saffra Grey", "Lumo", "Mirabel Ostrander and the Long Weekend Choir", "Pim",
    ]
    static let songNames = [
        "Opening", "Low Lanterns", "Fen", "Kite String", "A Song That Takes Its Time Getting to the Point",
        "Ottermill", "Hum", "Northern Glass", "Paper Boat", "Sundial", "Wren", "Copper Rain", "Quiet Engine",
        "Tessaly", "Vell", "Last Light at Calder Fell (Hand Test Long Song Title)",
    ]
    static let oneSong = albumNames.firstIndex(of: "Ka")!
    static let noCover = albumNames.firstIndex(of: "Pell")!

    static let songs: [Track] = albumNames.indices.flatMap { a in
        let artist = artistNames[a % artistNames.count]
        let album = Album(id: "applemusic:album:sh\(a)", name: albumNames[a], artist: artist)
        let count = a == oneSong ? 1 : 4 + (a * 5) % 11
        return (0..<count).map { n in
            let id = firstSong(of: a) + n
            let cover = a != noCover
            return Track(id: "applemusic:song:sh\(id)", title: songNames[(a * 3 + n) % songNames.count], artist: artist,
                         duration: a == 0 && n == 0 ? 20 : Double(120 + (a * 37 + n * 53) % 220),
                         coverID: cover ? SimWalk.cover(a, 300) : nil, album: album, disc: 1, number: n + 1,
                         largeCoverID: cover ? SimWalk.cover(a, 1200) : nil)
        }
    }
    /// The number of songs before album `a`, for unique song IDs.
    private static func firstSong(of a: Int) -> Int {
        (0..<a).reduce(0) { $0 + ($1 == oneSong ? 1 : 4 + ($1 * 5) % 11) }
    }

    static let listNames = ["Zz", "Hand Mix", "Long Drives Through the Imaginary Countryside at Dawn", "Short Ones", "Everything Once"]
    static let lists: [Playlist] = listNames.indices.map {
        Playlist(id: "applemusic:playlist:sh\($0)", name: listNames[$0], tracks: [], trackCount: listSongs($0).count)
    }

    /// Playlist `p`'s songs: a fixed step through all songs; "Short Ones" starts with the 20 s song.
    static func listSongs(_ p: Int) -> [Track] {
        let count = [3, 18, 40, 6, songs.count][p]
        let step = [5, 7, 3, 11, 1][p]
        return (0..<count).map { songs[($0 * step) % songs.count] }
    }

    /// The songs that a list, album or other context of the store holds, in their order.
    static func contextSongs(_ context: String?) -> [Track] {
        guard let context else { return songs }
        if Album.isID(context) { return Album.songs(context, in: songs) }
        if context.hasPrefix("applemusic:playlist:sh"), let p = Int(context.dropFirst("applemusic:playlist:sh".count)),
           lists.indices.contains(p) {
            return listSongs(p)
        }
        if Playlist.isArtistID(context) { return [] }
        return songs  // Albums, Songs, the All list, Liked Songs
    }

    let words = LibraryWords.appleMusic
    var onProgress: (@MainActor (_ playlist: String, _ done: Int, _ total: Int, _ albums: Int) -> Void)?

    func playlists() async -> [Playlist]? { await read(); return Self.lists }
    func rereadPlaylists() async -> [Playlist]? { await playlists() }
    func reread(_ playlist: String) async -> [Track]? { await tracks(of: playlist) }
    func track(_ id: String) async -> Track? { Self.songs.first { $0.id == id } }
    func prefetch() async -> LibraryCount { LibraryCount(playlists: Self.lists, songs: Self.songs) }
    func logIn(page: String?) async -> LoginResult { .ok }
    func cancelLogIn() async {}
    func restoreSession() async -> LoginResult { .ok }
    func logOut() {}

    func tracks(of playlist: String) async -> [Track]? {
        await read()
        let songs = Self.contextSongs(playlist)
        onProgress?(playlist, songs.count, songs.count, Set(songs.compactMap(\.album)).count)
        return songs
    }

    /// A read takes a moment, as MusicKit's.
    private func read() async { try? await Task.sleep(for: .milliseconds(150)) }
}

/// Plays nothing, in real time: the time moves each second, a song ends at its length and the
/// next one of its list follows (Shuffle and Repeat as the local player, `LocalQueue`), Next and
/// Previous move in the list, and a seek moves the time. After the list's last song: `.trackEnded`.
@MainActor final class SimHandPlayer: Player {
    var send: ((Action) -> Void)?
    private var songs: [Track] = []
    private var queue = LocalQueue(count: 0, start: nil, shuffle: false, repeatMode: .off)
    private var shuffle = false
    private var repeatMode = RepeatMode.off
    private var generation = 0
    private var t = 0.0
    private var playing = false
    /// The song that a begin moved to and that is not reported yet (`.trackChanged` comes 200 ms
    /// later); a pause keeps it, so the resume reports it (Codex on #1262).
    private var unannounced: String?
    /// The list ran out: Play starts its last song again from 0 (Codex on #1262).
    private var ended = false
    private var clock: Task<Void, Never>?

    func load(trackID: String, context: String?, autoplay: Bool, generation: Int) {
        self.generation = generation
        songs = SimHandLibrary.contextSongs(context)
        if !songs.contains(where: { $0.id == trackID }) { songs = SimHandLibrary.songs.filter { $0.id == trackID } }
        guard let start = songs.firstIndex(where: { $0.id == trackID }) else {
            clock?.cancel(); playing = false
            send?(.loadFailed("That song can’t play here", generation: generation))
            return
        }
        queue = LocalQueue(count: songs.count, start: start, shuffle: shuffle, repeatMode: repeatMode)
        playing = autoplay
        begin(start)
    }

    func pause() { playing = false; clock?.cancel() }
    func resume() {
        guard let i = queue.current, !playing else { return }
        if ended {
            ended = false
            t = 0
            unannounced = songs[i].id
        }
        playing = true
        run()
    }
    func stop() { playing = false; ended = false; unannounced = nil; clock?.cancel(); songs = []; queue = LocalQueue(count: 0, start: nil, shuffle: shuffle, repeatMode: repeatMode) }

    func next(generation: Int) {
        self.generation = generation
        if let i = queue.next() { begin(i) } else { end() }
    }
    func prev(generation: Int) {
        self.generation = generation
        if let i = queue.prev() { begin(i) }
    }
    func setShuffle(_ on: Bool) { shuffle = on; queue.setShuffle(on) }
    func setRepeat(_ mode: RepeatMode) { repeatMode = mode; queue.repeatMode = mode }
    func seek(to seconds: Double, generation: Int) {
        self.generation = generation
        guard let i = queue.current else { return }
        t = min(max(0, seconds.rounded(.down)), songs[i].duration)
        send?(.position(t, generation: generation))
    }
    func setVolume(_ percent: Int) {}

    /// Song `i` from its start, reported as the engine would after a moment.
    private func begin(_ i: Int) {
        t = 0
        ended = false
        unannounced = songs[i].id
        run()
    }

    /// The end of the list: nothing plays; the song stays on screen.
    private func end() {
        playing = false
        ended = true
        clock?.cancel()
        send?(.trackEnded(generation: generation))
    }

    private func run() {
        clock?.cancel()
        clock = Task { @MainActor [weak self] in
            if let id = self?.unannounced {
                try? await Task.sleep(for: .milliseconds(200))
                guard !Task.isCancelled, let self, self.unannounced == id else { return }
                self.unannounced = nil
                // The newest generation: a seek in the 200 ms gives a new one (Codex on #1262).
                self.send?(.trackChanged(id, playing: self.playing, generation: self.generation))
                self.send?(.position(self.t, generation: self.generation))  // a load with a start place sought it first
            }
            while !Task.isCancelled, self?.playing == true {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                self?.tick()
            }
        }
    }

    private func tick() {
        guard let i = queue.current else { return }
        t += 1
        if t < songs[i].duration { send?(.position(t, generation: generation)); return }
        if let n = queue.trackEnded() { begin(n) } else { end() }
    }
}
#endif
