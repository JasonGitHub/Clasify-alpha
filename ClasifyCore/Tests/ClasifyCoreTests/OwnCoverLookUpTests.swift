import Testing
@testable import ClasifyCore

/// #1453: a song's item in the phone's music library. A fake library with made-up songs.
@Suite struct OwnCoverLookUpTests {
    final class Phone: OwnCoverItems {
        var list: [OwnCoverItem], noPicture: Set<UInt64> = [], clock = 0.0, openTakes = 0.0
        private(set) var single = 0, titles = 0, whole = 0, opened: [UInt64] = []
        init(_ list: [OwnCoverItem]) { self.list = list }
        func item(_ id: UInt64) -> OwnCoverItem? { single += 1; return list.first { $0.persistentID == id } }
        func items(titled title: String) -> [OwnCoverItem] { titles += 1; return list.filter { $0.key.hasPrefix(title) } }
        func all() -> [OwnCoverItem] { whole += 1; return list }
        func opens(_ id: UInt64) -> Bool { opened.append(id); clock += openTakes; return !noPicture.contains(id) }
    }
    static func item(_ id: UInt64, album: UInt64, artwork: Bool = true) -> OwnCoverItem {
        .init(persistentID: id, key: "t\(id)|", album: album, artwork: artwork)
    }
    static func song(_ id: String, _ title: String) -> OwnCoverSong { .init(id: id, key: title + "|", title: title) }

    @Test func aSongIsFoundByItsIDSignedOrNotElseByItsName() {
        let big = UInt64(bitPattern: -5)
        let phone = Phone([Self.item(1, album: 9), Self.item(big, album: 9), Self.item(3, album: 8)])
        var look = OwnCoverLookUp()
        let songs = [Self.song("1", "x"), Self.song("-5", "x"), Self.song("i.abc", "t3"), Self.song("77", "gone")]
        #expect(look.find(songs, in: phone, now: { phone.clock }) == ["1": 1, "-5": big, "i.abc": 3])
        #expect(phone.opened == [1, 3] && phone.whole == 0)  // one picture per album
        _ = look.find(songs, in: phone, now: { phone.clock })
        #expect(phone.single == 3 && phone.titles == 2 && phone.opened.count == 2)  // kept until `forget`
        #expect(look.line(check: [Self.song("1", "x"), Self.song("5", "x")], in: phone)
            == "own covers 3: no server cover 4, by ID 2, by name 1, not found 1, with artwork 3, albums opened 2 of 2, not opened yet 0; "
                + "check by ID 1 of 2, pictures 1; read 0 ms")
        look.forget()
        phone.list = []
        #expect(look.find(songs, in: phone, now: { phone.clock }).isEmpty)
    }

    @Test func twoItemsWithTheSameNameGiveNoCover() {
        let twin = OwnCoverItem(persistentID: 2, key: "t1|", album: 1, artwork: true)
        var look = OwnCoverLookUp()
        #expect(look.find([Self.song("i.a", "t1")], in: Phone([Self.item(1, album: 1), twin]), now: { 0 }).isEmpty)
    }

    /// iOS can say "artwork" and give no picture: the song keeps the notes mark.
    @Test func anAlbumWhosePictureDoesNotOpenGivesNoCover() {
        let phone = Phone([Self.item(1, album: 9), Self.item(2, album: 9), Self.item(3, album: 8, artwork: false)])
        phone.noPicture = [1]
        var look = OwnCoverLookUp()
        let songs = (1...3).map { Self.song("\($0)", "x") }
        #expect(look.find(songs, in: phone, now: { 0 }).isEmpty && phone.opened == [1])
        phone.noPicture = []
        look.forget()
        #expect(look.find(songs, in: phone, now: { 0 }) == ["1": 1, "2": 2])
    }

    /// The CTO's point b: the whole library is read only for many songs, once, and pictures are
    /// opened for 2 s at most.
    @Test func aLargeLibraryIsReadOnceAndItsPicturesOpenForTwoSecondsAtMost() {
        let phone = Phone((1...1_000).map { Self.item($0, album: ($0 - 1) / 2 + 1) })
        phone.openTakes = 0.5
        var look = OwnCoverLookUp()
        #expect(look.find((1...200).map { Self.song("\($0)", "x") }, in: phone, now: { phone.clock }).count == 200)
        #expect(phone.whole == 0 && phone.single == 200 && phone.opened.count == 4)
        look.forget()
        #expect(look.find((1...1_000).map { Self.song("\($0)", "x") }, in: phone, now: { phone.clock }).count == 1_000)
        #expect(phone.whole == 1 && phone.single == 200)
    }

    /// The main case, a large library of own files: one read of the library, then no query per song,
    /// also for songs it does not have. Only one picture per album is opened.
    @Test func aLargeLibraryOfOwnFilesAsksNothingPerSong() {
        let phone = Phone((1...5_000).map { Self.item($0, album: ($0 - 1) / 10 + 1) })
        var look = OwnCoverLookUp()
        let songs = (1...5_000).map { Self.song($0 % 2 == 0 ? "\($0)" : "i.\($0)", "t\($0)") } + [Self.song("9999", "gone")]
        #expect(look.find(songs, in: phone, now: { 0 }).count == 5_000)
        #expect(phone.whole == 1 && phone.single == 0 && phone.titles == 0)
        #expect(phone.opened.count == 500)
    }
}
