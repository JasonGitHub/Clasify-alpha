#if SIM_WALK || (DEBUG && targetEnvironment(simulator))
import ClasifyCore
import Foundation

/// Hand test mode (Jason's OK 01:49 JST 12-24): the scheme "myPod iPhone (fake music)" runs the
/// app in the Simulator with the launch argument `-FakeMusic`. The store then gets this library
/// and a player that plays nothing but moves in real time. The person drives every screen;
/// `SimWalkRun` does not run. Only in a Debug build for the Simulator (or a `SIM_WALK` build):
/// never on a device, never in TestFlight (Release) or the store build (Store). The walk
/// (`-SimWalk`) keeps its own data.
///
/// Real albums (Jason 02:26-02:29 JST 12-24): real names, track titles and lengths, and covers
/// loaded at run time from Apple's image server at the phone's sizes (300 and 1200 px) through
/// the normal cover path and disk store; with no network they fail as on a phone. The table is
/// text only, made by scripts/simhand/covers.py from Apple's public iTunes lookup; no picture
/// or audio file is in the repo. Clean albums and tracks only (Apple's "notExplicit"), since the
/// repo is public and the screens are shown. Test cases: "Her Majesty" (Abbey Road) is 25 s, a single has
/// one song, a long and a short album title, and the made-up album "Pell" has no cover.
@MainActor final class SimHandLibrary: Library {
    /// Album, artist, cover address (with no size part), and the songs (title, seconds).
    static let albums: [(name: String, artist: String, cover: String?, songs: [(String, Int)])] = [
        ("Abbey Road (2019 Mix)", "The Beatles", "https://is1-ssl.mzstatic.com/image/thumb/Music211/v4/48/53/43/485343e3-dd6a-0034-faec-f4b6403f8108/13UMGIM63890.rgb.jpg",
         [("Come Together (2019 Mix)", 260), ("Something (2019 Mix)", 182), ("Maxwell's Silver Hammer (2019 Mix)", 208), ("Oh! Darling (2019 Mix)", 207), ("Octopus's Garden (2019 Mix)", 171), ("I Want You (She's So Heavy) [2019 Mix]", 467), ("Here Comes the Sun (2019 Mix)", 186), ("Because (2019 Mix)", 166), ("You Never Give Me Your Money (2019 Mix)", 243), ("Sun King (2019 Mix)", 146), ("Mean Mr. Mustard (2019 Mix)", 66), ("Her Majesty (2019 Mix)", 25)]),
        ("21", "Adele", "https://is1-ssl.mzstatic.com/image/thumb/Music221/v4/eb/ca/25/ebca2596-cd1e-b295-91a3-771c868d0a79/191404113868.png",
         [("Rolling in the Deep", 228), ("Rumour Has It", 223), ("Turning Tables", 250), ("Don't You Remember", 243), ("Set Fire to the Rain", 243), ("He Won't Go", 278), ("Take It All", 228), ("I'll Be Waiting", 241), ("One and Only", 348), ("Lovesong", 316), ("Someone Like You", 285), ("I Found a Boy", 217)]),
        ("1989 (Taylor's Version) [Deluxe]", "Taylor Swift", "https://is1-ssl.mzstatic.com/image/thumb/Music116/v4/8e/35/6c/8e356cc2-0be4-b83b-d29e-b578623df2ac/23UM1IM34052.rgb.jpg",
         [("Welcome To New York (Taylor's Version)", 213), ("Blank Space (Taylor's Version)", 232), ("Style (Taylor's Version)", 231), ("Out Of The Woods (Taylor's Version)", 236), ("All You Had To Do Was Stay (Taylor's Version)", 193), ("Shake It Off (Taylor's Version)", 219), ("I Wish You Would (Taylor's Version)", 208), ("Bad Blood (Taylor's Version)", 211), ("Wildest Dreams (Taylor's Version)", 220), ("How You Get The Girl (Taylor's Version)", 248), ("This Love (Taylor’s Version)", 250), ("I Know Places (Taylor's Version)", 196)]),
        ("Sgt. Pepper's Lonely Hearts Club Band (2017 Mix)", "The Beatles", "https://is1-ssl.mzstatic.com/image/thumb/Music125/v4/64/85/d2/6485d219-91ac-5481-2668-7eab1320436d/21UMGIM57007.rgb.jpg",
         [("Sgt. Pepper's Lonely Hearts Club Band (2017 Mix)", 122), ("With A Little Help From My Friends (2017 Mix)", 165), ("Lucy In The Sky With Diamonds (2017 Mix)", 208), ("Getting Better (2017 Mix)", 167), ("Fixing A Hole (2017 Mix)", 158), ("She's Leaving Home (2017 Mix)", 206), ("Being For The Benefit Of Mr. Kite! (2017 Mix)", 159), ("Within You Without You (2017 Mix)", 308), ("When I'm Sixty-Four (2017 Mix)", 160), ("Lovely Rita (2017 Mix)", 166), ("Good Morning Good Morning (2017 Mix)", 154), ("Sgt. Pepper's Lonely Hearts Club Band (Reprise) [2017 Mix]", 81)]),
        ("Born to Run", "Bruce Springsteen", "https://is1-ssl.mzstatic.com/image/thumb/Music115/v4/0a/02/f7/0a02f7a1-ca2a-c0d7-7192-50314971721f/884977157031.jpg",
         [("Thunder Road", 289), ("Tenth Avenue Freeze-Out", 191), ("Night", 181), ("Backstreets", 392), ("Born to Run", 270), ("She's the One", 270), ("Meeting Across the River", 199), ("Jungleland", 573)]),
        ("Thriller", "Michael Jackson", "https://is1-ssl.mzstatic.com/image/thumb/Music115/v4/32/4f/fd/324ffda2-9e51-8f6a-0c2d-c6fd2b41ac55/074643811224.jpg",
         [("Wanna Be Startin' Somethin'", 363), ("Baby Be Mine", 260), ("The Girl Is Mine (with Paul McCartney)", 222), ("Thriller", 359), ("Beat It", 258), ("Billie Jean", 294), ("Human Nature", 246), ("P.Y.T. (Pretty Young Thing)", 238), ("The Lady in My Life", 298)]),
        ("Rumours", "Fleetwood Mac", "https://is1-ssl.mzstatic.com/image/thumb/Music124/v4/4d/13/ba/4d13bac3-d3d5-7581-2c74-034219eadf2b/081227970949.jpg",
         [("Second Hand News", 176), ("Dreams", 258), ("Never Going Back Again", 134), ("Don't Stop", 193), ("Go Your Own Way", 224), ("Songbird", 201), ("The Chain", 268), ("You Make Loving Fun", 214), ("I Don't Want to Know", 197), ("Oh Daddy", 236), ("Gold Dust Woman", 296)]),
        ("MTV Unplugged In New York (Live Acoustic)", "Nirvana", "https://is1-ssl.mzstatic.com/image/thumb/Music125/v4/46/24/33/462433f9-ee74-2d60-4538-859826a7bed7/00720642472729.rgb.jpg",
         [("About a Girl (Live Acoustic)", 218), ("Come As You Are (Live Acoustic)", 254), ("Jesus Doesn't Want Me for a Sunbeam (Live Acoustic)", 277), ("The Man Who Sold the World (Live Acoustic)", 261), ("Pennyroyal Tea (Live Acoustic)", 221), ("Dumb (Live Acoustic)", 173), ("Polly (Live Acoustic)", 196), ("On a Plain (Live Acoustic)", 225), ("Something In the Way (Live Acoustic)", 242), ("Plateau (Live Acoustic)", 218), ("Oh, Me (Live Acoustic)", 206), ("Lake of Fire (Live Acoustic)", 176)]),
        ("OK Computer", "Radiohead", "https://is1-ssl.mzstatic.com/image/thumb/Music116/v4/07/60/ba/0760ba0f-148c-b18f-d0ff-169ee96f3af5/634904078164.png",
         [("Airbag", 288), ("Paranoid Android", 387), ("Subterranean Homesick Alien", 268), ("Exit Music (For a Film)", 267), ("Let Down", 300), ("Karma Police", 264), ("Fitter Happier", 117), ("Electioneering", 231), ("Climbing Up the Walls", 285), ("No Surprises", 229), ("Lucky", 259), ("The Tourist", 327)]),
        ("Random Access Memories", "Daft Punk", "https://is1-ssl.mzstatic.com/image/thumb/Music115/v4/e8/43/5f/e8435ffa-b6b9-b171-40ab-4ff3959ab661/886443919266.jpg",
         [("Give Life Back to Music", 274), ("The Game of Love", 322), ("Giorgio by Moroder", 545), ("Within", 229), ("Instant Crush", 338), ("Lose Yourself to Dance", 354), ("Touch", 499), ("Get Lucky", 370), ("Beyond", 290), ("Motherboard", 342), ("Fragments of Time", 280), ("Doin' it Right", 251)]),
        ("Parachutes", "Coldplay", "https://is1-ssl.mzstatic.com/image/thumb/Music221/v4/f5/93/8c/f5938c49-964c-31d1-4b33-78b634f71fb7/190295978075.jpg",
         [("Don't Panic", 137), ("Shiver", 299), ("Spies", 318), ("Sparks", 227), ("Yellow", 269), ("Trouble", 271), ("Parachutes", 46), ("High Speed", 254), ("We Never Change", 249), ("Everything's Not Lost", 435)]),
        ("Tapestry", "Carole King", "https://is1-ssl.mzstatic.com/image/thumb/Music115/v4/68/b6/0e/68b60e89-9d41-e8a1-bba2-05c750f0832b/dj.hwpyamqm.jpg",
         [("I Feel the Earth Move", 179), ("So Far Away", 235), ("It's Too Late", 234), ("Home Again", 149), ("Beautiful", 188), ("Way Over Yonder", 286), ("You've Got a Friend", 310), ("Where You Lead", 200), ("Will You Love Me Tomorrow?", 252), ("Smackwater Jack", 222), ("Tapestry", 195), ("(You Make Me Feel Like) A Natural Woman", 228)]),
        ("WHEN WE ALL FALL ASLEEP, WHERE DO WE GO?", "Billie Eilish", "https://is1-ssl.mzstatic.com/image/thumb/Music115/v4/1a/37/d1/1a37d1b1-8508-54f2-f541-bf4e437dda76/19UMGIM05028.rgb.jpg",
         [("!!!!!!!", 14), ("bad guy", 194), ("xanny", 244), ("you should see me in a crown", 181), ("all the good girls go to hell", 169), ("wish you were gay", 222), ("when the party's over", 196), ("8", 173), ("my strange addiction", 180), ("bury a friend", 193), ("ilomilo", 156), ("listen before i go", 243)]),
        ("Graceland", "Paul Simon", "https://is1-ssl.mzstatic.com/image/thumb/Music115/v4/a7/73/c1/a773c1f0-281c-324c-204f-540444080ea8/886443445697.jpg",
         [("The Boy In the Bubble", 239), ("Graceland", 291), ("I Know What I Know (with General M.D. Shirinda & the Gaza Sisters)", 193), ("Gumboots (with the Boyoyo Boys)", 165), ("Diamonds On the Soles of Her Shoes", 351), ("You Can Call Me Al", 281), ("Under African Skies", 217), ("Homeless (with Ladysmith Black Mambazo)", 228), ("Crazy Love, Vol. II", 259), ("That Was Your Mother (with Good Rockin' Dopsie and the Twisters)", 173), ("All Around the World or the Myth of Fingerprints (with Los Lobos)", 199)]),
        ("Whitney", "Whitney Houston", "https://is1-ssl.mzstatic.com/image/thumb/Music115/v4/86/b5/25/86b525b1-bff1-4bf6-6112-531251b3d672/dj.hthdmusj.jpg",
         [("I Wanna Dance with Somebody (Who Loves Me)", 293), ("Just the Lonely Talking Again", 334), ("Love Will Save the Day", 325), ("Didn't We Almost Have It All", 307), ("So Emotional", 277), ("Where You Are", 251), ("Love Is a Contact Sport", 260), ("You're Still My Man", 259), ("For the Love of You", 334), ("Where Do Broken Hearts Go", 279), ("I Know Him So Well", 270)]),
        ("Kind of Blue", "Miles Davis", "https://is1-ssl.mzstatic.com/image/thumb/Music/7f/9f/d6/mzi.vtnaewef.jpg",
         [("So What", 548), ("Freddie Freeloader", 588), ("Blue In Green", 336), ("All Blues", 693), ("Flamenco Sketches", 561)]),
        ("Songs In The Key Of Life", "Stevie Wonder", "https://is1-ssl.mzstatic.com/image/thumb/Music221/v4/d1/f4/bb/d1f4bbe5-bac3-2cdb-eebb-bb30b0fbde4e/19UMGIM40715.rgb.jpg",
         [("Love's In Need Of Love Today", 426), ("Have A Talk With God", 162), ("Village Ghetto Land", 205), ("Contusion", 226), ("Sir Duke", 234), ("I Wish", 252), ("Knocks Me Off My Feet", 216), ("Pastime Paradise", 208), ("Summer Soft", 254), ("Ordinary Pain", 383), ("Isn't She Lovely", 394), ("Joy Inside My Tears", 390)]),
        ("Arrival (Bonus Track Version)", "ABBA", "https://is1-ssl.mzstatic.com/image/thumb/Music125/v4/69/4d/b4/694db440-1fdd-0112-16a0-ae501501cb32/14UMGIM07610.rgb.jpg",
         [("When I Kissed the Teacher", 182), ("Dancing Queen", 232), ("My Love, My Life", 232), ("Dum Dum Diddle", 173), ("Knowing Me, Knowing You", 242), ("Money, Money, Money", 186), ("That's Me", 195), ("Why Did It Have to Be Me?", 201), ("Tiger", 175), ("Arrival", 182), ("Fernando", 253), ("Happy Hawaii", 263)]),
        ("AM", "Arctic Monkeys", "https://is1-ssl.mzstatic.com/image/thumb/Music211/v4/69/9c/b5/699cb5d6-115c-ff73-9d26-e57ea4350d72/887828031795.png",
         [("Do I Wanna Know?", 272), ("R U Mine?", 202), ("One for the Road", 206), ("Arabella", 207), ("I Want It All", 184), ("No. 1 Party Anthem", 243), ("Mad Sounds", 215), ("Fireside", 181), ("Why'd You Only Call Me When You're High?", 161), ("Snap Out of It", 193), ("Knee Socks", 258), ("I Wanna Be Yours", 184)]),
        ("Feels Like Home (Deluxe Edition)", "Norah Jones", "https://is1-ssl.mzstatic.com/image/thumb/Music124/v4/32/0a/e6/320ae656-e1d6-a49d-eead-06a84d3987ce/19UMGIM49910.rgb.jpg",
         [("Sunrise", 201), ("What Am I to You?", 210), ("Those Sweet Words", 203), ("Carnival Town", 192), ("In the Morning", 247), ("Be Here to Love Me", 209), ("Creepin' In (feat. Dolly Parton)", 184), ("Toes", 227), ("Humble Me", 276), ("Above Ground", 224), ("The Long Way Home", 193), ("The Prettiest Thing", 232)]),
        ("Purple Rain", "Prince & The Revolution", "https://is1-ssl.mzstatic.com/image/thumb/Music211/v4/00/17/f2/0017f24f-e580-b77a-71a8-1bc7b75881bf/603497822065.jpg",
         [("Let's Go Crazy", 279), ("Take Me with U", 234), ("The Beautiful Ones", 314), ("Computer Blue", 240), ("Darling Nikki", 254), ("When Doves Cry", 354), ("I Would Die 4 U", 170), ("Baby I'm a Star", 264), ("Purple Rain", 522)]),
        ("The Rise and Fall of Ziggy Stardust and the Spiders from Mars (2012 Remaster)", "David Bowie", "https://is1-ssl.mzstatic.com/image/thumb/Music114/v4/5f/fa/56/5ffa56c2-ea1f-7a17-6bad-192ff9b6476d/825646124206.jpg",
         [("Five Years (2012 Remaster)", 284), ("Soul Love (2012 Remaster)", 214), ("Moonage Daydream (2012 Remaster)", 281), ("Starman (2012 Remaster)", 254), ("It Ain't Easy (2012 Remaster)", 178), ("Lady Stardust (2012 Remaster)", 201), ("Star (2012 Remaster)", 168), ("Hang on to Yourself (2012 Remaster)", 160), ("Ziggy Stardust (2012 Remaster)", 194), ("Suffragette City (2012 Remaster)", 206), ("Rock 'n' Roll Suicide (2012 Remaster)", 178)]),
        ("Come Away With Me (Super Deluxe Edition)", "Norah Jones", "https://is1-ssl.mzstatic.com/image/thumb/Music122/v4/80/7b/02/807b023b-fb9e-de08-4c62-dd45d7d2317e/22UMGIM10696.rgb.jpg",
         [("Don't Know Why", 186), ("Seven Years", 145), ("Cold Cold Heart", 219), ("Feelin' The Same Way", 177), ("Come Away With Me", 198), ("Shoot The Moon", 237), ("Turn Me On", 155), ("Lonestar", 186), ("I've Got To See You Again", 253), ("Painter Song", 162), ("One Flight Down", 186), ("Nightingale", 252)]),
        ("Goodbye Yellow Brick Road (2014 Remaster)", "Elton John", "https://is1-ssl.mzstatic.com/image/thumb/Music122/v4/b3/60/b6/b360b655-4d28-179d-d0d4-4e128ebdf4c9/13UAEIM19273.rgb.jpg",
         [("Funeral for a Friend / Love Lies Bleeding (2014 Remaster)", 667), ("Candle In the Wind (2014 Remaster)", 229), ("Bennie and the Jets (2014 Remaster)", 323), ("Goodbye Yellow Brick Road (2014 Remaster)", 193), ("This Song Has No Title (2014 Remaster)", 143), ("Grey Seal (2014 Remaster)", 240), ("Jamaica Jerk-Off (2014 Remaster)", 218), ("I've Seen That Movie Too (2014 Remaster)", 358), ("Sweet Painted Lady (2014 Remaster)", 234), ("The Ballad of Danny Bailey (1909-1934) [2014 Remaster]", 263), ("Dirty Little Girl (2014 Remaster)", 300), ("All the Girls Love Alice (2014 Remaster)", 308)]),
        ("serena joy - Single", "Olivia Rodrigo", "https://is1-ssl.mzstatic.com/image/thumb/Music221/v4/74/88/51/748851f3-26da-36f5-65a3-d41fe0b292ec/26UM1IM06641.rgb.jpg",
         [("serena joy", 186)]),
        ("Pell", "Odo", nil, [("Opening", 141), ("Low Lanterns", 198), ("Kite String", 176)]),
    ]

    static let songs: [Track] = albums.indices.flatMap { a in
        let entry = albums[a]
        let album = Album(id: "applemusic:album:sh\(a)", name: entry.name, artist: entry.artist)
        let first = albums[..<a].reduce(0) { $0 + $1.songs.count }
        return entry.songs.indices.map { n in
            Track(id: "applemusic:song:sh\(first + n)", title: entry.songs[n].0, artist: entry.artist,
                  duration: Double(entry.songs[n].1), coverID: entry.cover.map { $0 + "/300x300bb.jpg" },
                  album: album, disc: 1, number: n + 1, largeCoverID: entry.cover.map { $0 + "/1200x1200bb.jpg" })
        }
    }

    static let listNames = ["Zz", "Hand Mix", "Long Drives Through the Imaginary Countryside at Dawn", "Short Ones", "Everything Once"]
    static let lists: [Playlist] = listNames.indices.map {
        Playlist(id: "applemusic:playlist:sh\($0)", name: listNames[$0], tracks: [], trackCount: listSongs($0).count)
    }

    /// Playlist `p`'s songs: a fixed step through all songs; "Short Ones" holds the shortest
    /// songs, shortest first ("!!!!!!!" 14 s, "Her Majesty" 25 s).
    static func listSongs(_ p: Int) -> [Track] {
        if p == 3 { return Array(songs.sorted { $0.duration < $1.duration }.prefix(6)) }
        let count = min([3, 18, 40, 0, songs.count][p], songs.count)
        let step = [5, 7, 3, 1, 1][p]
        return (0..<count).map { songs[($0 * step) % songs.count] }
    }

    /// #1292: the downloaded songs of hand mode (`DownloadedRead.stand`), so Offline Mode and
    /// no network can be tried by hand: the first 8 albums and the playlist "Short Ones".
    static let downloadedAlbums = 8
    static let downloaded: DownloadedSet = {
        let albumIDs = Set((0..<downloadedAlbums).map { "applemusic:album:sh\($0)" })
        let kept = songs.filter { $0.album.map { albumIDs.contains($0.id) } ?? false }
        return DownloadedSet(songs: Set(kept.map(\.id)), playlists: [lists[3].id], artistNames: Set(kept.map(\.artist)))
    }()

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
