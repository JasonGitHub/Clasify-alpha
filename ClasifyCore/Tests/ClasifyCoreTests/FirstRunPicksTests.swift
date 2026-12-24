import Testing

@testable import ClasifyCore

/// Covers flow (Jason's build OK 12:26 JST 12-19, spec covers-flow-build-spec.md 2): the covers
/// flow along the silk in 90 slots; each slot fixes its album as it fades in. They loop through
/// the albums in list order, never the same album next to itself on a wave (Jason 14:05 JST 12-19).
@Suite struct FirstRunPicksTests {
    /// A run frame by frame (60 a second) from Allow to 16 s: the covers on the screen each frame.
    static func run(_ albums: Int, ready: (Double) -> Set<Int> = { _ in Set(0..<1000) })
        -> (picks: FirstRunPicks, frames: [[(slot: Int, cover: String)]], covers: [String]) {
        let covers = (0..<min(albums, FirstRunFlow.coverLimit)).map { "album-\($0)" }
        var picks = FirstRunPicks(), frames: [[(slot: Int, cover: String)]] = []
        for f in 0...(16 * 60) {
            let t = Double(f) / 60, loaded = ready(t)
            let now = Set(covers.enumerated().filter { loaded.contains($0.offset) }.map(\.element))
            frames.append(picks.frame(at: t, covers: covers, ready: now))
        }
        return (picks, frames, covers)
    }

    @Test func theSlotsAreTheMocks() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSlotsAreTheMocks") }

        let slots = FirstRunPicks.slots
        #expect(slots.count == 90 && slots.enumerated().allSatisfy { $0.element.lane == $0.offset % 2 })
        // Seed 31: the mock's first slot.
        #expect(abs(slots[0].born - -0.72116428) < 1e-6 && abs(slots[0].f - 0.45730839) < 1e-6 && abs(slots[0].z - 0.00024262) < 1e-6)
        for lane in 0..<2 {
            let born = slots.filter { $0.lane == lane }.map(\.born)
            #expect(born.first! > -1.1 + 0.34 - 1e-9 && born.first! < -1.1 + 0.84)
            #expect(zip(born, born.dropFirst()).allSatisfy { $1 - $0 >= 0.34 - 1e-9 && $1 - $0 <= 0.84 + 1e-9 })
        }
        #expect(slots.allSatisfy { $0.f >= 0.22 && $0.f <= 0.78 && $0.size >= 26 && $0.size <= 40 })
        // Glossy cards (chip 11): 70 + 30 z units a second, 26 + 14 z units, `ff` across the wave.
        let s = slots[5]
        #expect(s.x(at: s.born) == 650 && abs(s.x(at: s.born + 2) - (650 - 2 * (70 + 30 * s.z))) < 1e-9)
        #expect(abs(s.size - (26 + 14 * s.z)) < 1e-9 && abs(s.across - (0.5 + (s.f - 0.5) * 1.2)) < 1e-9)
        #expect(!s.shows(at: s.born + (710 + 1) / s.speed()))  // gone past x -60
        #expect(s.speed(passing: false) == 85 && s.x(at: s.born + 2, passing: false) == 480)  // under 15 albums
        #expect(!slots[0].shows(at: 0.49) && slots[0].shows(at: 0.5) && slots[0].fadeInAt == 0.5)  // none before 0.5 s
    }

    /// Jason (14:05 JST 12-19): "they may never repeat consecutively, but entire thing can loop".
    /// On each wave, no two covers next to each other show the same album (2 or more albums);
    /// one album shows once at a time. A slot never changes its cover.
    @Test(arguments: [0, 1, 2, 3, 15, 60, 185, 400])
    func noAlbumIsNextToItselfOnAWave(albums: Int) {
        let (picks, frames, covers) = Self.run(albums)
        var held: [Int: String] = [:]
        for frame in frames {
            for lane in 0..<2 {
                let wave = frame.filter { $0.slot % 2 == lane }.sorted { $0.slot < $1.slot }
                #expect(zip(wave, wave.dropFirst()).allSatisfy { $0.cover != $1.cover }, "neighbours with \(albums) albums")
            }
            if albums == 1 { #expect(frame.count <= 1) }
            for (slot, cover) in frame {
                #expect(held[slot, default: cover] == cover)
                held[slot] = cover
            }
        }
        // In list order: slot i shows album i mod the count (2 albums: each wave in turn).
        if albums >= 3 { #expect((0..<3).allSatisfy { picks.picks[$0] == covers[$0] }) }
        if albums >= 2 { #expect(picks.empty == 0 && picks.drawn == 59) }  // every slot shows a cover
        if albums >= 90 { #expect(picks.repeats == 0) }  // more albums than slots: none again
        if albums == 15 || albums == 2 { #expect(picks.repeats > 0) }  // the loop comes round
        if albums == 1 { #expect(picks.drawn > 1 && picks.empty > 0) }  // once at a time, gaps
        if albums == 0 { #expect(picks.drawn == 0 && frames.allSatisfy(\.isEmpty)) }
        #expect(Self.noNeighbourRepeats(picks) || albums == 1)
    }

    /// On each wave, the covers drawn one after the other (slot order) are never the same album.
    static func noNeighbourRepeats(_ picks: FirstRunPicks) -> Bool {
        (0..<2).allSatisfy { lane in
            let wave = picks.picks.filter { $0.key % 2 == lane }.sorted { $0.key < $1.key }.map(\.value)
            return zip(wave, wave.dropFirst()).allSatisfy { $0 != $1 }
        }
    }

    /// Designer 2 (12-19): under 15 albums all cards move at 85 units a second (no passing), so
    /// on each wave the cards next to each other BY PLACE never show the same album, in every
    /// frame. From 15 albums they pass (their own speeds).
    @Test(arguments: Array(2...14))
    func underFifteenAlbumsNoNeighboursByPlaceAreEqual(albums: Int) {
        let (picks, frames, _) = Self.run(albums)
        for (f, frame) in frames.enumerated() {
            let t = Double(f) / 60
            for lane in 0..<2 {
                let wave = frame.filter { $0.slot % 2 == lane }.sorted { picks.x($0.slot, at: t, albums: albums) > picks.x($1.slot, at: t, albums: albums) }
                #expect(zip(wave, wave.dropFirst()).allSatisfy { $0.cover != $1.cover }, "\(albums) albums at \(t) s")
            }
        }
        #expect(frames.joined().allSatisfy { !picks.passing($0.slot, albums: albums) })
        let many = Self.run(15)
        #expect(many.frames.joined().allSatisfy { many.picks.passing($0.slot, albums: 15) })
    }

    /// Codex on #1058: on each wave the cards next to each other BY PLACE never show the same
    /// album, also while pictures load and when the album count changes.
    static func byPlaceDiffer(_ albums: Int, covers: (Double) -> [String], ready: (Double, [String]) -> Set<String>) -> Bool {
        var picks = FirstRunPicks(), ok = true
        for f in 0...(16 * 60) {
            let t = Double(f) / 60, list = covers(t)
            let frame = picks.frame(at: t, covers: list, ready: ready(t, list))
            for lane in 0..<2 {
                let wave = frame.filter { $0.slot % 2 == lane }.sorted { picks.x($0.slot, at: t, albums: albums) > picks.x($1.slot, at: t, albums: albums) }
                ok = ok && zip(wave, wave.dropFirst()).allSatisfy { $0.cover != $1.cover }
            }
        }
        return ok
    }

    @Test func noAlbumComesNextToItselfByPlaceWhilePicturesLoad() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noAlbumComesNextToItselfByPlaceWhilePicturesLoad") }

        func list(_ n: Int) -> [String] { (0..<n).map { "album-\($0)" } }
        #expect(Self.byPlaceDiffer(15, covers: { _ in list(15) }) { _, _ in ["album-0", "album-1"] })
        #expect(Self.byPlaceDiffer(103, covers: { _ in list(103) }) { t, c in Set(c.enumerated().filter { t >= 3 || $0.offset % 3 == 0 }.map(\.element)) })
        #expect(Self.byPlaceDiffer(15, covers: { _ in list(15) }) { t, c in t >= 3 ? Set(c) : ["album-0", "album-1"] })
        #expect(Self.byPlaceDiffer(103, covers: { list($0 < 3 ? 10 : 103) }) { _, c in Set(c) })
        for n in [15, 16, 60, 103] { #expect(Self.byPlaceDiffer(n, covers: { _ in list(n) }) { _, c in Set(c) }) }
    }

    /// A read that changes the album count (10, then 200 at 3 s) never makes a card jump: each
    /// slot keeps the speed rule it started with.
    @Test func aCardKeepsItsSpeedWhenTheAlbumCountChanges() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aCardKeepsItsSpeedWhenTheAlbumCountChanges") }

        var picks = FirstRunPicks(), last: [Int: Double] = [:]
        let small = (0..<10).map { "album-\($0)" }, large = (0..<103).map { "album-\($0)" }
        for f in 0...(10 * 60) {
            let t = Double(f) / 60, covers = t < 3 ? small : large
            for (slot, _) in picks.frame(at: t, covers: covers, ready: Set(covers)) {
                let x = picks.x(slot, at: t, albums: covers.count)
                if let before = last[slot] { #expect(before - x >= 0 && before - x <= 100.0 / 60 + 1e-9) }
                last[slot] = x
            }
        }
        #expect(!picks.passing(0, albums: 103) && picks.passing(80, albums: 103))
    }

    /// Codex on #1057: while some pictures are not in memory, the covers drawn still never repeat
    /// next to each other on a wave (2 albums, one in: a wave shows it with gaps, not a run).
    @Test func noRepeatNextToItselfWhilePicturesLoad() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noRepeatNextToItselfWhilePicturesLoad") }

        let two = Self.run(2) { _ in [0] }
        #expect(Self.noNeighbourRepeats(two.picks) && two.picks.drawn == 2 && two.picks.empty > 0)
        let few = Self.run(15) { t in t < 4 ? Set(stride(from: 0, to: 15, by: 4)) : Set(0..<15) }
        #expect(Self.noNeighbourRepeats(few.picks) && few.picks.drawn > 30)
        let late = Self.run(2) { t in t < 4 ? [0] : [0, 1] }
        #expect(Self.noNeighbourRepeats(late.picks) && late.picks.picks.values.contains("album-1"))
    }

    @Test func twoAlbumsTakeTurnsOnEachWave() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) twoAlbumsTakeTurnsOnEachWave") }

        #expect((0..<8).map { FirstRunPicks.album(for: $0, count: 2)! } == [0, 1, 1, 0, 0, 1, 1, 0])
        #expect((0..<6).map { FirstRunPicks.album(for: $0, count: 15)! } == [0, 1, 2, 3, 4, 5])
        #expect(FirstRunPicks.album(for: 16, count: 15) == 1 && FirstRunPicks.album(for: 3, count: 0) == nil)
    }

    /// A picture that comes late never pops into a slot on the screen: the slot that found none
    /// stays empty; the next slots take the albums that are in by then, in list order.
    @Test func aLatePictureDoesNotPopIn() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLatePictureDoesNotPopIn") }

        let (picks, frames, _) = Self.run(185) { t in t < 3 ? Set(stride(from: 0, to: 103, by: 3)) : Set(0..<103) }
        let early = frames[Int(2.9 * 60)].map(\.cover)
        #expect(!early.isEmpty && early.allSatisfy { Int($0.dropFirst(6))! % 3 == 0 })
        var held: [Int: String] = [:]
        for frame in frames {
            for (slot, cover) in frame {
                #expect(held[slot, default: cover] == cover)
                held[slot] = cover
            }
        }
        // Slots that showed before 3 s and stayed on the screen still show the same cover after.
        let before = Dictionary(uniqueKeysWithValues: frames[Int(2.9 * 60)].map { ($0.slot, $0.cover) })
        for (slot, cover) in frames[Int(3.5 * 60)] where before[slot] != nil { #expect(before[slot] == cover) }
        #expect(Self.noNeighbourRepeats(picks))  // a stand-in may come again, never next to itself
    }

    @Test func aSlotKeepsItsAnswer() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSlotKeepsItsAnswer") }

        var picks = FirstRunPicks()
        #expect(picks.pick(1, covers: ["a", "b", "c"], ready: ["b"], onScreen: []) == "b")
        #expect(picks.pick(1, covers: ["a", "b", "c"], ready: [], onScreen: []) == "b")
        #expect(picks.pick(0, covers: ["a", "b", "c"], ready: [], onScreen: []) == nil)  // none in: empty
        #expect(picks.pick(0, covers: ["a", "b", "c"], ready: ["a", "b"], onScreen: []) == nil)  // empty for good
        #expect(picks.pick(2, covers: ["a", "b", "c"], ready: ["a", "b"], onScreen: []) == "a")  // "c" not in: the next
        #expect(picks.pick(3, covers: ["a", "b", "c"], ready: ["a", "b"], onScreen: ["b"]) == "a")  // its album
        #expect(picks.pick(9, covers: ["a", "b", "c"], ready: ["a", "b", "c"], onScreen: []) == "b")  // "a" was last on its wave
        #expect(picks.pick(4, covers: ["a", "b", "c"], ready: ["a", "b", "c"], onScreen: ["b"]) == "b")  // loops, on the screen too
        #expect(picks.pick(5, covers: ["a"], ready: ["a"], onScreen: ["a"]) == nil)  // one album: once at a time
        #expect(picks.empty == 2 && picks.repeats == 3 && picks.drawn == 5)
    }

    @Test func theFlowLineHasCountsOnly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFlowLineHasCountsOnly") }

        #expect(FirstRunPicks.flowLine(albums: 185, shown: 24, empty: 0, again: 0)
            == "first run flow: 185 albums, 24 covers shown, 0 empty, 0 again")
        #expect(FirstRunPicks.flowLine(albums: 1, shown: 2, empty: 9, again: 1) == "first run flow: 1 album, 2 covers shown, 9 empty, 1 again")
    }

    @Test func theSameAlbumNameAndArtistIsOneAlbum() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSameAlbumNameAndArtistIsOneAlbum") }

        let a = FirstRunAlbum(cover: "lib-1", name: "Blue Train", artist: "John Coltrane")
        let b = FirstRunAlbum(cover: "song-9", name: " blue train", artist: "JOHN COLTRANE ")
        let c = FirstRunAlbum(cover: "lib-2", name: "Blue Train", artist: "Someone Else")
        #expect(a.key == b.key && a.key != c.key)
        #expect(FirstRunAlbum(cover: "x").key != FirstRunAlbum(cover: "y").key)
        let song = Track(id: "t", title: "Moment's Notice", artist: "John Coltrane", duration: 1, coverID: "song-9",
                         album: Album(id: "al", name: "Blue Train"))
        #expect(FirstRunAlbum(song)?.key == a.key)
    }

    @Test func theReadAsksForMoreAlbumsThanSlots() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theReadAsksForMoreAlbumsThanSlots") }

        #expect(FirstRunFlow.coverLimit == 103 && FirstRunPicks.slots.count < FirstRunFlow.coverLimit)
    }

    @Test func theLogLineHasCountsAndTimesOnly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLogLineHasCountsAndTimesOnly") }

        #expect(FirstRunPicks.logLine(albums: 185, knownMs: 640, atPen: 40, atPenOf: 103, atEnd: 103)
            == "first run covers: 185 albums read, known at 640 ms, loaded at the pen start 40 of 103, 103 at the end")
        #expect(FirstRunPicks.logLine(albums: 0, knownMs: nil, atPen: 0, atPenOf: 0, atEnd: 0)
            == "first run covers: 0 albums read, known at -, loaded at the pen start 0 of 0, 0 at the end")
    }

    /// Codex P2 on #1038: the first read keys a library song by its LIBRARY album (album artist),
    /// so a compilation with songs by several artists is one album. The small read gives each
    /// song the album artist of the album of that title in its album read, so it keys the same
    /// and takes one song of the compilation. A title with no album read keeps the song artist.
    @Test func aCompilationIsOneAlbumWithTheFirstReadsKey() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aCompilationIsOneAlbumWithTheFirstReadsKey") }

        let albums: [(name: String, artist: String)] = [("Now 100", "Various Artists"), ("Blue", "Joni Mitchell"),
                                                        ("Greatest Hits", "Queen"), ("Greatest Hits", "ABBA")]
        let songs: [(album: String?, artist: String)] = [
            ("Now 100", "Artist A"), ("now 100 ", "Artist B"), ("Blue", "Joni Mitchell"),
            ("Greatest Hits", "ABBA"), ("Greatest Hits", "Someone"), ("Not Read", "X"), (nil, "Y"),
        ]
        let keyed = FirstRunAlbum.withLibraryArtists(songs, albums: albums)
        #expect(keyed.map { $0.artist } == ["Various Artists", "Various Artists", "Joni Mitchell", "ABBA", "Someone", "X", "Y"])
        #expect(FirstRunAlbum.onePerAlbum(keyed, limit: 103) == [0, 2, 3, 4, 5])
        let track = Track(id: "t", title: "Song", artist: "Artist B", duration: 1, coverID: "c",
                          album: Album(id: "al", name: "Now 100", artist: "Various Artists"))
        #expect(FirstRunAlbum(cover: "c", name: keyed[1].album, artist: keyed[1].artist).key == FirstRunAlbum(track)?.key)
    }

    /// CTO on #1038 (3d3e383): the tile places count only library albums that can get a cover
    /// (MusicKit gives them an artwork), so no place waits for an album with no art. A count read
    /// that reached its limit may have more albums past it: then the limit counts, as on main
    /// where the first read sees them all.
    @Test func theAlbumCountForThePlacesLeavesOutAlbumsWithNoArt() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theAlbumCountForThePlacesLeavesOutAlbumsWithNoArt") }

        let sixty = (0..<60).map { $0 % 3 != 0 }  // 20 of 60 with no artwork
        #expect(FirstRunAlbum.placeCount(hasArt: sixty, limit: 103) == 40)
        #expect(FirstRunAlbum.placeCount(hasArt: Array(repeating: true, count: 29), limit: 103) == 29)
        #expect(FirstRunAlbum.placeCount(hasArt: (0..<103).map { $0 % 2 == 0 }, limit: 103) == 103)  // more may follow
        #expect(FirstRunAlbum.placeCount(hasArt: [], limit: 103) == 0)
    }

    /// Plan C (CTO OK 19:18 JST 12-18): the small read takes one song per album, in order, with
    /// the key the first read gives the same song's album (album name + song artist). Songs with
    /// no album name are left to the first read.
    @Test func theSmallSongReadTakesOneSongPerAlbumWithTheFirstReadsKey() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSmallSongReadTakesOneSongPerAlbumWithTheFirstReadsKey") }

        let songs: [(album: String?, artist: String)] = [
            ("Blue Train", "John Coltrane"), (" blue train", "JOHN COLTRANE "), (nil, "x"), ("", "x"),
            ("Kind of Blue", "Miles Davis"), ("Blue Train", "Lee Morgan"), ("Giant Steps", "John Coltrane"),
        ]
        #expect(FirstRunAlbum.onePerAlbum(songs, limit: 103) == [0, 4, 5, 6])
        #expect(FirstRunAlbum.onePerAlbum(songs, limit: 2) == [0, 4])
        #expect(FirstRunAlbum.onePerAlbum([], limit: 2).isEmpty)
        let track = Track(id: "t", title: "Moment's Notice", artist: "John Coltrane", duration: 1, coverID: "c",
                          album: Album(id: "al", name: "Blue Train", artist: "John Coltrane"))
        #expect(FirstRunAlbum(cover: "c", name: songs[1].album, artist: songs[1].artist).key == FirstRunAlbum(track)?.key)
    }
}
