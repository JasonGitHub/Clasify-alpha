import AppKit
import ClasifyCore
import CoreGraphics
import CryptoKit
import SwiftUI
import Testing

@testable import ClasifySkins

/// A signed-in state with two playlists and Liked Songs. `platform`: the Mac App Store version's tests.
func sampleState(platform: Platform = .mac) -> AppState {
    var s = AppState(platform: platform)
    s.deviceColor = .silver
    s.signedIn = true
    s.stack = [Frame(screen: .main)]
    s.library = [
        Playlist(id: Playlist.likedSongsID, name: "Liked Songs", tracks: [
            Track(id: "spotify:track:1", title: "Paper Planes", artist: "M.I.A.", duration: 205),
            Track(id: "spotify:track:2", title: "Hey Ya!", artist: "OutKast", duration: 235,
                  coverID: String(repeating: "ab", count: 20)),
        ]),
        Playlist(id: "spotify:playlist:a", name: "Road Trip", tracks: (1...12).map {
            Track(id: "spotify:track:r\($0)", title: "Song \($0)", artist: "Band \($0)", duration: 180)
        }),
        Playlist(id: "spotify:playlist:b", name: "Empty", tracks: []),
    ]
    return s
}

@Suite struct LabelsTests {
    @Test func titlesFollowTheMockup() {
        let s = sampleState()
        #expect(Labels.title(.login, in: s) == "Log In")  // card AX
        #expect(Labels.title(.main, in: s) == "myPod")
        #expect(Labels.title(.auth, in: s) == "Log In")
        #expect(Labels.title(.tracks(playlist: "spotify:playlist:a"), in: s) == "Road Trip")
        #expect(Labels.title(.confirm, in: s) == "Log out?")
        #expect(Labels.title(.now, in: s) == "Now Playing")
    }

    /// Card BN: Apple Music's library rows, lists and empty messages.
    @Test func appleMusicLibraryRowsUseTheCardWords() {
        var s = sampleState()
        s.words = .appleMusic
        let artist = "applemusic:artist:1"
        s.artists = [Playlist(id: artist, name: "The Lowlights", tracks: [])]
        #expect(Labels.row(.artists, on: .main, in: s).label == "Artists")
        #expect(Labels.row(.songs, on: .main, in: s).label == "Songs")
        #expect(Labels.row(.artist(artist), on: .artists, in: s).label == "The Lowlights")
        #expect(Labels.row(.playlist(Playlist.likedSongsID), on: .playlists, in: s).label == "Favorite Songs")
        #expect(Labels.title(.artists, in: s) == "Artists")
        #expect(Labels.title(.tracks(playlist: Playlist.songsID), in: s) == "Songs")
        #expect(Labels.title(.tracks(playlist: artist), in: s) == "The Lowlights")
        s.artists = []
        s.stack.append(Frame(screen: .artists))
        #expect(Labels.message(for: s.top, in: s)?.title == "No artists")
        s.stack = [Frame(screen: .main), Frame(screen: .tracks(playlist: Playlist.songsID))]
        #expect(Labels.message(for: s.top, in: s)?.body == "Add songs to your library in Apple Music. Press MENU to go back.")
    }

    /// CLA-103: the liked list's row and title use the name that the `Library` gives.
    @Test func likedListUsesTheLibraryName() {
        var s = sampleState()
        s.likedSongsName = "Favorite Songs"
        s.library.removeFirst()  // not read yet: the title falls back to the name
        #expect(Labels.row(.likedSongs, on: .main, in: s).label == "Favorite Songs")
        #expect(Labels.title(.tracks(playlist: Playlist.likedSongsID), in: s) == "Favorite Songs")
    }

    /// Card BM (CLA-103): the Service row shows the value of the last press, and the texts
    /// that name the service follow the active library.
    @Test func serviceRowAndTextsFollowTheService() {
        var s = sampleState()
        #expect(Labels.row(.service, on: .settings, in: s) == Labels.RowText(label: "Service", value: "Spotify"))
        s.pendingService = .appleMusic
        #expect(Labels.row(.service, on: .settings, in: s).value == "Apple Music")
        s.words = .appleMusic
        var error = Frame(screen: .playlists)
        error.error = true
        #expect(Labels.message(for: error, in: s)?.title == "Can’t reach Apple Music")
        s.library = []
        s.stack.append(Frame(screen: .albums))
        #expect(Labels.message(for: s.top, in: s)?.body == "Favorite songs in Apple Music to see their albums. Press MENU to go back.")
    }

    /// The iPhone's app is Settings (#1269) and its screen is a message with a button (CLA-407);
    /// the Mac keeps System Settings, its rows and the small device.
    @Test func accessIsOffNamesEachDevicesSettingsApp() {
        let frame = Frame(screen: .accessOff)
        let phone = sampleState(platform: .phone), mac = sampleState(platform: .mac)
        let line = "Apple Music access is off"
        let smallDevice = { (s: AppState) -> Bool in PreviewScreen.of(.accessOff, in: s) != nil }
        #expect(Labels.message(for: frame, in: phone) == .init(title: line, body: "Turn it on in Settings.",
                                                               mark: .init(kind: .cloud, line: line, button: "Open Settings")))
        #expect(Labels.title(.accessOff, in: phone) == "myPod" && !smallDevice(phone))
        #expect(Labels.message(for: frame, in: mac) == nil && Labels.title(.accessOff, in: mac) == "Log In")
        #expect(Labels.setupWords(for: frame, in: mac)?.line == "Turn it on in System Settings.")
        #expect(smallDevice(mac))
    }

    /// Card BM: the titles, rows and words of Pick Your Music, Access is off and Not subscribed.
    @Test func appleMusicSetupScreensUseTheCardWords() {
        var s = sampleState()
        #expect(Labels.title(.pickMusic, in: s) == "Pick Your Music" && Labels.title(.accessOff, in: s) == "Log In")
        #expect(Labels.row(.pickService(.appleMusic), on: .pickMusic, in: s).label == "Apple Music")
        #expect(Labels.row(.openPrivacy, on: .accessOff, in: s).label == "Open Settings")
        #expect(Labels.row(.useSpotify, on: .accessOff, in: s).label == "Use Spotify")
        #expect(Labels.setupWords(for: Frame(screen: .accessOff), in: s)?.headline == "Access is off")
        #expect(Labels.row(.getPremium, on: .premium, in: s).label == "Get Premium")
        s.words = .appleMusic
        #expect(Labels.row(.getPremium, on: .premium, in: s).label == "Get Apple Music")
        let words = Labels.setupWords(for: Frame(screen: .premium), in: s)
        #expect(words == Labels.SetupWords(headline: "Not subscribed", line: "To play music, we need Apple Music."))
    }

    /// Card BW, 319 to 327: the words, the small device's mark and its cable on each Activate screen.
    @Test func activateScreensUseTheCardWords() {
        var s = sampleState()
        s.stack = [Frame(screen: .activate)]
        func words() -> Labels.SetupWords? { Labels.setupWords(for: s.top, in: s) }
        func device() -> PreviewScreen? { PreviewScreen.of(.activate, in: s)?.screen }
        func cable() -> SyncCable.Plug? { PreviewScreen.of(.activate, in: s)?.cable }
        #expect(Labels.title(.activate, in: s) == "Activate" && Labels.message(for: s.top, in: s) == nil)
        #expect(words() == .init(headline: "Join the beta", line: "Add your email\nin your browser.", footnote: "No password. One click in a mail."))
        #expect(device() == .badge(.mail, word: "Join") && cable() == .on)  // 319
        s.activateOpenMail = 0; s.activateStopAt = 1000
        #expect(words() == .init(headline: "Take your time", line: "Your browser is open.\nAdd your email there."))
        #expect(device() == .badge(.mail, word: "Join") && cable() == .light)  // 320
        s.activateOpenMail = nil; s.activation = .waiting(email: "sam@example.com", mail: 1)
        #expect(words() == .init(headline: "Check your mail", line: "We sent a link to", email: "sam@example.com"))
        #expect(device() == .badge(.mail, word: "Sent") && cable() == .light)  // 321
        s.activateStopAt = 0
        #expect(words() == .init(headline: "Check your mail", line: "Click the link we sent to", email: "sam@example.com"))
        #expect(device() == .badge(.mailRests, word: "Sent") && cable() == .on)  // 322
        s.activation = .active()
        #expect(words() == .init(headline: "Welcome to the beta", line: "Thanks for joining us."))
        #expect(device() == .mark(ok: true, word: "Activated") && cable() == .light)  // 323
        let others: [(Activation, Labels.SetupWords, PreviewScreen)] = [
            (.mailBusy, .init(headline: "Mail is busy", line: "Many people are joining.\nPlease try again later."), .badge(.clock, word: "Busy")),
            (.full, .init(headline: "The beta is full", line: "You’re on the list.\nWe’ll write to you."), .badge(.people, word: "Full")),
            (.off, .init(headline: "Activation is off", line: "Write to us at\nfeedback@getmypod.app"), .badge(.power, word: "Off")),
            (.offline, .init(headline: "Can’t connect", line: "Check your internet,\nthen try again.",
                             footnote: "On a VPN or filter? Allow getmypod.app there."), .mark(ok: false, word: "Offline")),  // BW.1
        ]
        for (answer, text, mark) in others {  // 324 to 327
            s.activation = answer
            #expect(words() == text && device() == mark && cable() == .on)
        }
        let rows: [(Row, String)] = [
            (.openActivate, "Open browser"), (.openActivateAgain, "Open browser again"), (.cancelActivate, "Cancel"),
            (.sendAgain, "Send again"), (.useAnotherEmail, "Use another email"), (.checkMail, "Check again"), (.tryActivateAgain, "Try again"),
        ]
        for (row, label) in rows { #expect(Labels.row(row, on: .activate, in: s) == .init(label: label)) }
    }

    /// Card BI v2: the beta screens' words (233, 234), the tag (279) and About's version (235).
    @Test func betaScreensUseTheCardWords() throws {
        var s = sampleState()
        let end = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 12)))
        s.beta = BetaBuild(signed: end.timeIntervalSinceReferenceDate - 30 * BetaBuild.day)
        #expect(Labels.title(.betaSoon, in: s) == "Beta" && Labels.title(.betaEnded, in: s) == "Beta")
        #expect(Labels.message(for: Frame(screen: .betaSoon), in: s) == nil)  // its rows show
        #expect(Labels.setupWords(for: Frame(screen: .betaSoon), in: s)
            == .init(headline: "A fresh beta is out", line: "Get it any time before 14 Dec."))  // card BI.1, 317
        #expect(Labels.setupWords(for: Frame(screen: .betaEnded), in: s)
            == .init(headline: "Thanks for testing", line: "Get the new beta to keep listening."))  // 318
        // Card BV, change 312: the update notice.
        s.beta?.number = 286
        s.newBetaNow = 290
        #expect(Labels.title(.betaNew, in: s) == "Beta" && Labels.message(for: Frame(screen: .betaNew), in: s) == nil)
        #expect(Labels.setupWords(for: Frame(screen: .betaNew), in: s)
            == .init(headline: "A fresh beta is out", line: "You have Beta 286. Get the new one any time."))
        #expect(PreviewScreen.of(.betaNew, in: s)?.screen == .download(word: "Beta 290"))
        #expect(PreviewScreen.of(.betaNew, in: s)?.cable == .light && PreviewScreen.of(.betaSoon, in: s)?.cable == .light)  // 315, 316
        #expect(PreviewScreen.of(.betaEnded, in: s)?.cable == .off)
        #expect(Labels.row(.getNewBeta, on: .betaSoon, in: s) == .init(label: "Get New Beta"))
        #expect(Labels.row(.later, on: .betaSoon, in: s) == .init(label: "Later"))
        #expect(Labels.row(.quit, on: .betaEnded, in: s) == .init(label: "Quit"))
        #expect(Labels.aboutVersion(in: s, build: "209") == "\(Labels.version) Beta 209")
        for screen in [Screen.tracks(playlist: Playlist.likedSongsID), .now, .about] {
            #expect(Labels.betaTag(on: screen, in: s))
        }
        for screen in [Screen.main, .playlists, .albums, .artists, .settings, .betaSoon, .betaEnded, .betaNew, .login] {
            #expect(!Labels.betaTag(on: screen, in: s))
        }
        s.beta = nil  // an ad-hoc build
        #expect(Labels.aboutVersion(in: s, build: "209") == Labels.version)
        #expect(!Labels.betaTag(on: .now, in: s))
        s.beta = BetaBuild(signed: 1000, number: 209, launch: true)  // Jason 12-06: a launch build
        #expect(Labels.aboutVersion(in: s, build: "209") == Labels.version)
        for screen in [Screen.tracks(playlist: Playlist.likedSongsID), .now, .about] {
            #expect(!Labels.betaTag(on: screen, in: s))
        }
    }

    /// The launch build's update notice (Jason OK 17:27 JST 12-07, words-v1): the beta notice's look
    /// with its own words, no "beta" anywhere and no version number (Designer 2, 12-07).
    @Test func theLaunchBuildsUpdateNoticeHasItsOwnWords() {
        var s = sampleState()
        s.beta = BetaBuild(signed: 1000, number: 612, launch: true)
        s.newBetaNow = 640
        #expect(Labels.title(.betaNew, in: s) == "Update" && Labels.message(for: Frame(screen: .betaNew), in: s) == nil)
        #expect(Labels.setupWords(for: Frame(screen: .betaNew), in: s)
            == .init(headline: "A new version is out", line: "Get the new one any time."))
        #expect(Labels.row(.getNewBeta, on: .betaNew, in: s) == .init(label: "Get New Version"))
        #expect(Labels.row(.later, on: .betaNew, in: s) == .init(label: "Later"))
        #expect(PreviewScreen.of(.betaNew, in: s)?.screen == .download(word: "New version"))
        #expect(PreviewScreen.of(.betaNew, in: s)?.cable == .light)
        s.beta = BetaBuild(signed: 1000, number: 612)  // a beta keeps its words
        #expect(Labels.title(.betaNew, in: s) == "Beta" && Labels.row(.getNewBeta, on: .betaNew, in: s) == .init(label: "Get New Beta"))
    }

    /// Round 13 setup: the titles, the color rows, and the words that show until each screen is drawn.
    @Test func setupScreensUseTheBoardWords() {
        let s = sampleState()
        #expect(Labels.title(.color, in: s) == "Pick Your Color" && Labels.title(.yourMusic, in: s) == "Your Music")
        #expect(Labels.title(.spotifyApp, in: s) == "Spotify App" && Labels.title(.hello, in: s) == "")
        #expect(Labels.row(.color(.black), on: .color, in: s) == Labels.RowText(label: "Black"))
        #expect(Labels.message(for: Frame(screen: .hello), in: s) == nil)  // PocketHello draws it
        #expect(Labels.message(for: Frame(screen: .spotifyApp), in: s) == nil)  // card BB: its row shows
        let bb = Labels.setupWords(for: Frame(screen: .spotifyApp), in: s)
        #expect(bb == .init(headline: "One more thing", line: "We also need the Spotify app on this Mac."))
        #expect(Labels.row(.getSpotifyApp, on: .spotifyApp, in: s) == .init(label: "Get Spotify App"))
        // Card AX, screen 135 (CLA-66): no chevrons, and the login's title.
        #expect(Labels.title(.premium, in: s) == "Log In" && Labels.message(for: Frame(screen: .premium), in: s) == nil)
        let premium = Labels.setupWords(for: Frame(screen: .premium), in: s)
        #expect(premium == .init(headline: "Premium needed", line: "To play music, we need Spotify Premium."))
        #expect(Labels.row(.checkPremium, on: .premium, in: s) == .init(label: "Check again"))
        #expect(Labels.row(.getPremium, on: .premium, in: s) == .init(label: "Get Premium"))
        #expect(Labels.row(.premiumLogOut, on: .premium, in: s) == .init(label: "Log out"))
        #expect(PreviewScreen.of(.premium, in: s)?.screen == .mark(ok: false, word: "No Premium"))
        #expect(PreviewScreen.of(.premium, in: s)?.cable == .on)  // plugged in, the light resting
        #expect(SyncCable.lightOnce(at: -0.1).opacity == 0 && SyncCable.lightOnce(at: 1.1).opacity == 0)
        #expect(SyncCable.lightOnce(at: 0.5).opacity == 1 && abs(SyncCable.lightOnce(at: 0.5).distance - 75) < 0.5)
        // Card AY: the read, then "You’re all set" with the count.
        #expect(Labels.message(for: Frame(screen: .yourMusic, loading: true), in: s) == nil)
        #expect(Labels.setupWords(for: Frame(screen: .yourMusic, loading: true), in: s)?.headline == "Getting your music")
        #expect(Labels.setupWords(for: Frame(screen: .yourMusic), in: s)?.headline == "You’re all set")
        // Change 189: the same line for any library, with no song count.
        #expect(Labels.setupWords(for: Frame(screen: .yourMusic), in: s)?.line == "Enjoy your music.")
        // Card AY, change 188: three counts. Each shows when its number is known.
        func words(_ c: [(number: String, words: String)?]) -> [String?] { c.map { $0.map { "\($0.number) \($0.words)" } } }
        #expect(words(SetupProgress.counts(done: 0, total: 0, playlists: nil, albums: 0)) == [nil, nil, nil])
        #expect(SetupProgress.label(SetupProgress.counts(done: 0, total: 0, playlists: nil, albums: 0)) == "Getting your music")
        let counts = SetupProgress.counts(done: 1300, total: 1240, playlists: 107, albums: 84)
        #expect(words(counts) == ["107 playlists", "84 albums", "\(1240.formatted()) liked songs"])
        #expect(words(SetupProgress.counts(done: 1, total: 2, playlists: 1, albums: 1)) == ["1 playlist", "1 album", "1 liked song"])
        #expect(SetupProgress.label(counts) == "107 playlists, 84 albums, \(1240.formatted()) liked songs")
        // On Apple Music the count is the whole library: "songs", as Apple's own library says.
        let apple = (one: LibraryWords.appleMusic.oneSong, many: LibraryWords.appleMusic.manySongs)
        #expect(words(SetupProgress.counts(done: 631, total: 631, playlists: 3, albums: 52, songWords: apple)) == ["3 playlists", "52 albums", "631 songs"])
        #expect(words(SetupProgress.counts(done: 1, total: 1, playlists: 1, albums: 1, songWords: apple)) == ["1 playlist", "1 album", "1 song"])
        let spotify = (one: LibraryWords.spotify.oneSong, many: LibraryWords.spotify.manySongs)
        #expect(words(SetupProgress.counts(done: 1300, total: 1240, playlists: 107, albums: 84, songWords: spotify)) == words(counts))
        // CLA-84: the number column is as wide as the largest final count from the start.
        #expect(SetupProgress.widest(playlists: 107, albums: 84, total: 1240) == 1240.formatted())
        #expect(SetupProgress.widest(playlists: 2100, albums: 84, total: 455) == 2100.formatted())
        #expect(SetupProgress.widest(playlists: nil, albums: 0, total: 0) == "0")
        // Change 197: the bar and the counts grow steadily over the name time: 0.5 + 0.34 × 5 + 0.3 = 2.5 s for 6 names (CLA-80),
        // with 100 songs or more, or before the count is known (change 266).
        for songs in [nil, 100, 5000] as [Int?] {
            #expect(SetupProgress.grow(at: -1, names: 6, songs: songs) == 0 && abs(SetupProgress.grow(at: 1.25, names: 6, songs: songs) - 0.5) < 1e-9)
            #expect(SetupProgress.grow(at: 2.4, names: 6, songs: songs) < 1 && SetupProgress.grow(at: 2.51, names: 6, songs: songs) == 1)
        }
        #expect(SetupProgress.grow(at: 0.4, names: 1, songs: nil) == 0.5 && SetupProgress.grow(at: 0, names: 0, songs: nil) == 1)  // no names: the real values
        // Change 266: 20 songs or fewer take 1 s; 60 songs take 1.75 s.
        #expect(abs(SetupProgress.grow(at: 0.5, names: 6, songs: 15) - 0.5) < 1e-9 && SetupProgress.grow(at: 1.01, names: 6, songs: 15) == 1)
        #expect(abs(SetupProgress.grow(at: 0.875, names: 6, songs: 60) - 0.5) < 1e-9)
        let half = SetupProgress.shown(done: 455, total: 455, playlists: 107, albums: 84, grow: 0.5)
        #expect(half.done == 227 && half.playlists == 53 && half.albums == 42)  // rounded down
        let full = SetupProgress.shown(done: 455, total: 455, playlists: 107, albums: 84, grow: 1)
        #expect(full.done == 455 && full.playlists == 107 && full.albums == 84)  // they end at the real totals
        #expect(SetupProgress.shown(done: 100, total: 455, playlists: nil, albums: 30, grow: 0.5).done == 100)  // a slower read
        // Change 265: the bar fills smoothly, not in whole songs; the count stays a whole number.
        #expect(abs(SetupProgress.fill(done: 15, total: 15, grow: 0.53) - 0.53) < 1e-9)
        #expect(SetupProgress.shown(done: 15, total: 15, playlists: nil, albums: 0, grow: 0.53).done == 7)
        #expect(abs(SetupProgress.fill(done: 100, total: 400, grow: 0.5) - 0.25) < 1e-9)  // a slower read
        #expect(SetupProgress.fill(done: 0, total: 0, grow: 1) == 0 && SetupProgress.fill(done: 9, total: 8, grow: 1) == 1)
        // Liked Songs read before the list came: 0 until the list comes, then it grows from 0.
        #expect(SetupProgress.grow(now: 100, namesFrom: nil, names: 0, songs: 15, waiting: true) == 0)
        #expect(SetupProgress.grow(now: 101, namesFrom: 101, names: 6, songs: nil, waiting: false) == 0)
        #expect(abs(SetupProgress.grow(now: 102.25, namesFrom: 101, names: 6, songs: nil, waiting: false) - 0.5) < 1e-9)
        #expect(abs(SetupProgress.grow(now: 101.5, namesFrom: 101, names: 6, songs: 15, waiting: false) - 0.5) < 1e-9)
        // A count that comes 1.5 s after the names: the rest in 0.2 s.
        #expect(abs(SetupProgress.grow(now: 102.6, namesFrom: 101, names: 6, songs: 15, late: 1.5, waiting: false) - 0.8) < 1e-9)
        #expect(SetupProgress.grow(now: 100, namesFrom: nil, names: 0, songs: nil, waiting: false) == 1)  // the list read failed: the real values
        #expect(Labels.message(for: Frame(screen: .color), in: s) == nil)
    }

    /// Card AX: each login screen has its own headline, and only the first has the footnote.
    @Test func theLoginScreensUseTheBoardWords() {
        var s = sampleState()
        let words = { (screen: Screen) in Labels.setupWords(for: Frame(screen: screen), in: s) }
        #expect(words(.login) == .init(headline: "Your music is on Spotify", line: "We’ll open your browser.", footnote: "We never see your password."))
        #expect(words(.auth) == .init(headline: "Take your time", line: "Your browser is open.\nLog in there."))
        #expect(words(.loginFailed) == .init(headline: "That didn’t work", line: "No problem, it happens."))
        #expect(words(.loggedIn) == .init(headline: "You’re in", line: "Nice to meet you."))
        s.sessionEnded = true  // change 181: the same screen after the session expired
        #expect(words(.login) == .init(headline: "Log in again", line: "Your Spotify session ended.", footnote: "We never see your password."))
        #expect(words(.auth)?.headline == "Take your time" && words(.loginFailed)?.headline == "That didn’t work")
        s.sessionEnded = false
        #expect(words(.main) == nil && words(.color) == nil)
        #expect(Labels.row(.logIn, on: .login, in: s) == .init(label: "Log in with Spotify"))  // no chevron
        #expect(Labels.row(.openBrowser, on: .auth, in: s).label == "Open browser again")
        #expect(Labels.row(.tryAgain, on: .loginFailed, in: s).label == "Try again")
        s.restoring = true  // "Signing in…" shows on the whole screen, as before
        #expect(words(.login) == nil && Labels.title(.login, in: s) == "myPod")
    }

    @Test func theSongPanelShowsTheAlbumAndItsSongs() {
        var s = sampleState()
        let album = Album(id: "spotify:album:n", name: "Nevermind", artist: "Nirvana")
        s.library[0].tracks[0].album = album
        s.library[0].tracks[0].duration = 219
        let title = s.library[0].tracks[0].title
        #expect(Labels.panel(album.id, in: s) == .init(album: "Nevermind", artist: "Nirvana", songs: [.init(title: title, length: "3:39")]))
        #expect(Labels.title(.albumPanel(album: album.id), in: s) == "Cover Flow")  // the title bar stays
        let row = Labels.row(.track(s.library[0].tracks[0].id), on: .albumPanel(album: album.id), in: s)
        #expect(row.label == title)
        #expect(Labels.panel("spotify:album:gone", in: s).songs.isEmpty)
    }

    @Test func albumRowsShowTheAlbumAndItsArtist() {
        var s = sampleState()
        let album = Album(id: "spotify:album:n", name: "Nevermind")  // no album artist from Spotify
        s.library[0].tracks[0].album = album
        #expect(Labels.title(.albums, in: s) == "Albums")
        #expect(Labels.row(.albums, on: .main, in: s) == .init(label: "Albums", opens: true))
        // Two lines, like a song row; the artist of its first song stands in.
        #expect(Labels.row(.album(album.id), on: .albums, in: s) == .init(label: "Nevermind", detail: "M.I.A."))
        #expect(Labels.title(.tracks(playlist: album.id), in: s) == "Nevermind")  // the album's song list
        s.current = TrackRef(playlist: album.id, track: "spotify:track:1")
        #expect(Labels.now(in: s)?.list == "Nevermind" && Labels.now(in: s)?.count == "1 of 1")
        s.stack = [Frame(screen: .main), Frame(screen: .albums), Frame(screen: .tracks(playlist: album.id))]
        s.library[0].tracks[0].album = nil  // its last song left Liked Songs
        #expect(Labels.message(for: s.top, in: s)?.body.hasPrefix("Spotify has no songs for this album") == true)
        s.stack.removeLast()
        #expect(Labels.message(for: s.top, in: s)?.title == "No albums")
        // Cover Flow shows the same albums, so it has the same words.
        #expect(Labels.title(.coverFlow, in: s) == "Cover Flow")
        #expect(Labels.row(.coverFlow, on: .main, in: s) == .init(label: "Cover Flow", opens: true))
        s.stack[s.stack.count - 1] = Frame(screen: .coverFlow)
        #expect(Labels.message(for: s.top, in: s)?.title == "No albums")
    }

    @Test func settingsRowsShowTheirValues() {
        var s = sampleState()
        s.shuffle = true
        s.repeatMode = .one
        #expect(Labels.row(.shuffle, on: .settings, in: s) == .init(label: "Shuffle", value: "Songs"))
        #expect(Labels.row(.repeatMode, on: .settings, in: s) == .init(label: "Repeat", value: "One"))
        #expect(Labels.row(.skin, on: .settings, in: s) == .init(label: "Skin", value: "Pocket"))
        #expect(Labels.row(.deviceColor, on: .settings, in: s) == .init(label: "Color", value: "Silver"))  // change 169
        s.deviceColor = .black
        #expect(Labels.row(.deviceColor, on: .settings, in: s) == .init(label: "Color", value: "Black"))
        #expect(Labels.row(.clicker, on: .settings, in: s) == .init(label: "Clicker", value: "On"))
        #expect(Labels.row(.lockScreen, on: .settings, in: s) == .init(label: "Lock Screen", value: "Hide"))  // CLA-357: Off by default
        s.lockScreen = true
        #expect(Labels.row(.lockScreen, on: .settings, in: s) == .init(label: "Lock Screen", value: "Show"))  // CLA-224; CLA-272: was On
        #expect(Labels.row(.menuBar, on: .settings, in: s) == .init(label: "Menu Bar", value: "On"))  // card AN.1, 346
        s.menuBar = false
        #expect(Labels.row(.menuBar, on: .settings, in: s) == .init(label: "Menu Bar", value: "Off"))
        #expect(Labels.row(.logOut, on: .settings, in: s) == .init(label: "Log out", opens: true))
    }

    @Test func thePlayingTrackRowShowsThePlayState() {
        var s = sampleState()
        let screen = Screen.tracks(playlist: "spotify:playlist:a")
        s.current = TrackRef(playlist: "spotify:playlist:a", track: "spotify:track:r2")
        s.isPlaying = true
        #expect(Labels.row(.track("spotify:track:r2"), on: screen, in: s) == .init(label: "Song 2", detail: "Band 2", playing: true))
        #expect(Labels.row(.track("spotify:track:r3"), on: screen, in: s) == .init(label: "Song 3", detail: "Band 3"))
        s.isPlaying = false
        #expect(Labels.row(.track("spotify:track:r2"), on: screen, in: s).playing)  // paused: still the speaker
    }

    @Test func messagesCoverTheScreensWithNoList() {
        var s = sampleState()
        var frame = Frame(screen: .playlists, loading: true)
        #expect(Labels.message(for: frame, in: s) == .init(title: "Loading…", spinner: true))
        frame.loading = false
        frame.error = true
        #expect(Labels.message(for: frame, in: s)?.title == "Can’t reach Spotify")
        #expect(Labels.message(for: Frame(screen: .playlists), in: s) == nil)
        #expect(Labels.message(for: Frame(screen: .tracks(playlist: "spotify:playlist:b")), in: s)?.title == "No songs")
        #expect(Labels.message(for: Frame(screen: .auth), in: s) == nil)  // card AX: its rows show
        #expect(Labels.message(for: Frame(screen: .about), in: s) == nil)  // About draws its own screen
        s.restoring = true
        #expect(Labels.message(for: Frame(screen: .login), in: s)?.title == "Signing in…")
    }

    @Test func nowPlayingTextShowsThePlaceInTheList() throws {
        var s = sampleState()
        s.current = TrackRef(playlist: "spotify:playlist:a", track: "spotify:track:r3")
        let now = try #require(Labels.now(in: s))
        #expect(now == .init(title: "Song 3", artist: "Band 3", list: "Road Trip", count: "3 of 12", duration: 180))
        s.current?.track = "spotify:track:unknown"  // not in Clasify's copy of the list
        #expect(Labels.now(in: s)?.title == "Spotify")  // never the raw ID
        #expect(Labels.now(in: s)?.artist == "")
        #expect(Labels.now(in: s)?.count == "")
        // CLA-170: while its read runs, the earlier song's words stay.
        s.readsPending = ["spotify:track:unknown": 0]
        s.heldWords = NowWords(title: "Song 3", artist: "Band 3")
        #expect(Labels.now(in: s)?.title == "Song 3" && Labels.now(in: s)?.artist == "Band 3")
        s.readsPending = [:]
        // After `.trackRead`, the details show, still with no place in the list.
        s.extraTracks = [Track(id: "spotify:track:unknown", title: "Radio", artist: "Band 9", duration: 200, coverID: "ab")]
        #expect(Labels.now(in: s) == .init(title: "Radio", artist: "Band 9", list: "Road Trip", count: "", duration: 200, coverID: "ab"))
    }

    @Test func playMarkFollowsThePlayState() {
        var s = sampleState()
        #expect(Labels.playMark(in: s) == nil)
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: "spotify:track:1")
        #expect(Labels.playMark(in: s) == .paused)
        s.isPlaying = true
        #expect(Labels.playMark(in: s) == .playing)
    }

    @Test func slidersFollowTheNowPlayingMode() {
        var s = sampleState()
        #expect(Labels.slider(in: s) == nil)
        s.nowMode = .shuffle
        #expect(Labels.slider(in: s) == .init(name: "Shuffle", stops: ["Off", "Songs"], index: 0))
        s.nowMode = .repeatMode
        s.repeatMode = .all
        #expect(Labels.slider(in: s) == .init(name: "Repeat", stops: ["Off", "One", "All"], index: 2))
    }

    @Test func batteryShowsItsLevelColorAndMark() {
        var s = sampleState()
        #expect(Labels.battery(in: s) == nil)  // no battery: no icon
        s.battery = Battery(level: 0.45, charging: false, onPower: false)
        #expect(Labels.battery(in: s) == .init(level: 0.45, red: false, mark: nil, label: "Battery 45%"))
        s.battery = Battery(level: 0.1, charging: true, onPower: true)
        // CLA-271: charging shows the real level, red when low, with the bolt.
        #expect(Labels.battery(in: s) == .init(level: 0.1, red: true, mark: .bolt, label: "Battery 10%, charging"))
        s.battery = Battery(level: 1, charging: false, onPower: true)
        #expect(Labels.battery(in: s) == .init(level: 1, red: false, mark: .plug, label: "Battery 100%, on power"))
        s.battery = Battery(level: 0.8, charging: false, onPower: true)  // macOS holds the charge
        #expect(Labels.battery(in: s) == .init(level: 0.8, red: false, mark: .plug, label: "Battery 80%, on power"))
        s.battery = Battery(level: 0.12, charging: false, onPower: false)
        #expect(Labels.battery(in: s) == .init(level: 0.12, red: true, mark: nil, label: "Battery 12%"))
    }

    @Test func times() {
        #expect(Labels.time(0) == "0:00")
        #expect(Labels.time(65.9) == "1:05")
        #expect(Labels.time(-3) == "0:00")
        #expect(Labels.time(.nan) == "0:00")
    }
}

@Suite @MainActor struct InputTests {
    @Test func keysMapToTheMockupActions() {
        #expect(PocketSkin.action(for: .upArrow) == .wheel(-1))
        #expect(PocketSkin.action(for: .downArrow) == .wheel(1))
        #expect(PocketSkin.action(for: .return) == .select)
        #expect(PocketSkin.action(for: .escape) == .menu)
        #expect(PocketSkin.action(for: .delete) == .menu)
        #expect(PocketSkin.action(for: .space) == .play)
        #expect(PocketSkin.action(for: .rightArrow) == .next)
        #expect(PocketSkin.action(for: "s") == .toggleShuffle)
        #expect(PocketSkin.action(for: "R") == .cycleRepeat)
        #expect(PocketSkin.action(for: .leftArrow) == .prev)
        #expect(PocketSkin.action(for: "x") == nil)
        #expect(PocketSkin.repeats(.wheel(1)))
        #expect(!PocketSkin.repeats(.play) && !PocketSkin.repeats(.select) && !PocketSkin.repeats(.next))
    }

    /// CLA-97: the input count goes with its step and never clicks; the step itself still does.
    @Test func theInputCountDoesNotClick() {
        #expect(PocketSkin.counts(.inputUsed(.wheelKeys)) && PocketSkin.counts(.inputUsed(.turn3DDrag)))
        #expect(!PocketSkin.counts(.wheel(1)) && !PocketSkin.counts(.play) && !PocketSkin.repeats(.inputUsed(.wheelKeys)))
        #expect(PocketSkin.followsTap(.nowCoverFly(token: 1)) && !PocketSkin.followsTap(.nowCoverTap))  // CLA-257: one click a tap
    }

    /// CLA-306 (Jason 11:16 and 12:08 JST 12-15): the Cover Flow finger's moves make no click
    /// sound; the click and tap per cover come from the store (`onFlowTick`). A tap on a cover
    /// is a press and clicks.
    @Test func theCoverFlowSwipeDoesNotClick() {
        #expect(!PocketSkin.clicks(.flowDrag(travel: 0.5)))
        #expect(!PocketSkin.clicks(.flowLift(velocity: 3)))
        #expect(PocketSkin.clicks(.flowTap(index: 2)))
        // CLA-336: a side cover's tap clicks through the store's step only; the middle one here.
        #expect(!PocketSkin.clicks(.flowTap(index: 2), sel: 1) && PocketSkin.clicks(.flowTap(index: 2), sel: 2))
        #expect(PocketSkin.clicks(.select) && PocketSkin.clicks(.menu) && PocketSkin.clicks(.play))
        #expect(!PocketSkin.clicks(.wheel(1)) && !PocketSkin.clicks(.inputUsed(.wheelKeys)))
    }

    /// #1228 (Jason 15:40 JST 12-23: a clicking sound when a swipe closes the album on a phone on
    /// its side): the page's finger moves and its lift make no click sound, as the Cover Flow
    /// finger's (CLA-306). The album screen's presses click: a tap beside the page, a song row,
    /// the bar's keys.
    @Test func theAlbumPageSwipeDoesNotClick() {
        #expect(!PocketSkin.clicks(.pageDrag(progress: 0.5)))
        #expect(!PocketSkin.clicks(.pageLift(velocity: -2)))
        #expect(PocketSkin.clicks(.albumClose) && PocketSkin.clicks(.songTap(row: 1)))
        #expect(PocketSkin.clicks(.barPlay) && PocketSkin.clicks(.barSongTap))
    }

    /// #1283 (Jason 04:14 JST 12-24, build 179: dragging the bar's progress line clicks): the
    /// line's finger moves, its lift and its cancel make no click sound, as the page swipe's
    /// (#1228). A tap on the line with no move is a tap on the bar's song: a press, it clicks.
    @Test func theProgressLineDragDoesNotClick() {
        #expect(!PocketSkin.clicks(.lineDrag(fraction: 0.2)))
        #expect(!PocketSkin.clicks(.lineLift))
        #expect(!PocketSkin.clicks(.lineCancel))
        #expect(PocketSkin.clicks(.barSongTap))
    }

    /// CLA-183, card CS: on Search, the keys type; ←/→, S, R and Space are no shortcuts there.
    @Test func keysTypeOnSearch() {
        func on(_ key: KeyEquivalent) -> Action? { PocketSkin.action(for: key, searching: true) }
        #expect(on("s") == .searchType("s") && on("R") == .searchType("R") && on("7") == .searchType("7"))
        #expect(on("é") == .searchType("é") && on(.space) == .searchType(" "))
        #expect(on(.delete) == .searchDelete && on(.escape) == .menu && on(.return) == .select)
        #expect(on(.upArrow) == .wheel(-1) && on(.downArrow) == .wheel(1))
        #expect(on(.leftArrow) == nil && on(.rightArrow) == nil && on("-") == nil && on(.tab) == nil)
        #expect(PocketSkin.repeats(.searchType("a")) && PocketSkin.repeats(.searchDelete))
        // Command, Option and Control keys never reach the table, so ⌘Q, ⌘W, ⌘H and ⌘, still work.
        #expect(!KeyCatcher.takes([.command]) && !KeyCatcher.takes([.option]) && !KeyCatcher.takes([.control]))
        #expect(KeyCatcher.takes([.shift]))
    }

    @Test func windowKeysMapToTheDeviceKeys() {
        #expect(KeyCatcher.key(keyCode: 126, characters: nil) == .upArrow)
        #expect(KeyCatcher.key(keyCode: 125, characters: nil) == .downArrow)
        #expect(KeyCatcher.key(keyCode: 123, characters: nil) == .leftArrow)
        #expect(KeyCatcher.key(keyCode: 124, characters: nil) == .rightArrow)
        #expect(KeyCatcher.key(keyCode: 36, characters: "\r") == .return)
        #expect(KeyCatcher.key(keyCode: 76, characters: "\u{3}") == .return)
        #expect(KeyCatcher.key(keyCode: 53, characters: nil) == .escape)
        #expect(KeyCatcher.key(keyCode: 51, characters: nil) == .delete)
        #expect(KeyCatcher.key(keyCode: 49, characters: " ") == .space)
        #expect(KeyCatcher.key(keyCode: 1, characters: "s") == "s")
        #expect(KeyCatcher.key(keyCode: 15, characters: "R") == "R")
        #expect(KeyCatcher.key(keyCode: 0, characters: nil) == nil)
        #expect(KeyCatcher.key(keyCode: 0, characters: "") == nil)
        #expect(PocketSkin.action(for: KeyCatcher.key(keyCode: 15, characters: "r")!) == .cycleRepeat)
    }

    @Test func menuShortcutKeysPassOn() {
        #expect(KeyCatcher.takes([]))
        #expect(KeyCatcher.takes([.shift, .capsLock]))
        #expect(KeyCatcher.takes([.numericPad, .function]))  // arrow keys carry these
        #expect(!KeyCatcher.takes([.command]))
        #expect(!KeyCatcher.takes([.option]))
        #expect(!KeyCatcher.takes([.control]))
        #expect(!KeyCatcher.takes([.shift, .command]))
    }

    /// CLA-79: keys for the device window, or for no window while the device is in front.
    @Test func windowKeysGoToTheDeviceOnly() {
        let device = NSObject(), help = NSObject()
        #expect(KeyCatcher.isForDevice(event: device, device: device, front: device, active: true))
        #expect(KeyCatcher.isForDevice(event: device, device: device, front: help, active: false))  // its own key event
        #expect(KeyCatcher.isForDevice(event: nil, device: device, front: device, active: true))  // the plain window is not key
        #expect(!KeyCatcher.isForDevice(event: nil, device: device, front: device, active: false))  // another app
        #expect(!KeyCatcher.isForDevice(event: nil, device: device, front: help, active: true))  // How to Use in front
        #expect(!KeyCatcher.isForDevice(event: nil, device: device, front: nil, active: true))
        #expect(!KeyCatcher.isForDevice(event: help, device: device, front: device, active: true))  // How to Use is key
    }

    @Test func wheelZonesFollowTheMockup() {
        // The 225 point wheel: its center is at 112.5, and the center button's radius is 40.8.
        #expect(ClickWheel.zone(at: CGPoint(x: 112.5, y: 112.5)) == .center)
        #expect(ClickWheel.zone(at: CGPoint(x: 140, y: 140)) == .center)
        #expect(ClickWheel.zone(at: CGPoint(x: 112.5, y: 18)) == .menu)
        #expect(ClickWheel.zone(at: CGPoint(x: 24, y: 112.5)) == .prev)
        #expect(ClickWheel.zone(at: CGPoint(x: 201, y: 112.5)) == .next)
        #expect(ClickWheel.zone(at: CGPoint(x: 112.5, y: 206)) == .play)
        #expect(ClickWheel.zone(at: CGPoint(x: 70, y: 45)) == nil)  // the ring between buttons
        #expect(ClickWheel.zone(at: CGPoint(x: 2, y: 2)) == nil)  // outside the circle
    }

    @Test func clockwiseAnglesGrow() {
        let right = ClickWheel.angle(of: CGPoint(x: 220, y: 112.5))
        let below = ClickWheel.angle(of: CGPoint(x: 112.5, y: 220))
        #expect(abs(right) < 0.001)
        #expect(abs(below - 90) < 0.001)  // a quarter turn clockwise
    }

    @Test func systemSoundMatchesSynthesizedClick() throws {
        let url = try #require(Clicker.classicURL)
        let bundled = try Data(contentsOf: url)
        #expect(bundled == Clicker.wav())
    }

    @Test func clickIsAShortMonoWAV() {
        let wav = Clicker.wav()
        let samples = Clicker.samples
        #expect(samples.count == 528)  // 11.979 ms at 44.1 kHz
        let size: Int = 44 + samples.count * 2  // the header, then 16-bit samples
        #expect(wav.count == size)
        #expect(wav.prefix(4) == Data("RIFF".utf8))
    }

    /// Pin the full WAV, including gain, sample rate and encoding, to the synthetic render.
    @Test func clickMatchesSyntheticClassicRender() {
        let digest = SHA256.hash(data: Clicker.wav())
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        #expect(hex == "0f4129fdea098d7dd42c96dbcee78f7db6208b0f16d8e417d539a093063355cf")
    }

    /// CLA-121: a click that waited for the sound output more than 100 ms is dropped, so no burst
    /// of late clicks plays after the first one.
    @Test func aLateClickIsDropped() {
        let asked = ContinuousClock.now
        #expect(Clicker.fresh(asked: asked, now: asked))
        #expect(Clicker.fresh(asked: asked, now: asked + .milliseconds(100)))
        #expect(!Clicker.fresh(asked: asked, now: asked + .milliseconds(101)))
        #expect(!Clicker.fresh(asked: asked, now: asked + .milliseconds(400)))  // the first-play wait
    }

    /// CLA-121: asking for a click returns at once. The sound plays on the click queue.
    @Test func askingForAClickDoesNotWait() {
        let start = ContinuousClock.now
        for _ in 0..<20 { Clicker.shared.click() }
        #expect(ContinuousClock.now - start < .milliseconds(50))
    }

    @Test func theMarqueeLoopFollowsTheLabelLength() {
        #expect(Labels.marqueeLoop(String(repeating: "x", count: 30)) == 11)  // 222 points: round(222 / 28 + 3)
        #expect(Labels.marqueeLoop(String(repeating: "夏", count: 17)) == 11)  // a CJK character counts as 13 points
        #expect(Labels.marqueeLoop("The Longest Road Trip Playlist Ever Made") == 14)  // 296 points
        #expect(Labels.marqueeLoop("Short") == 5)  // the shortest loop
    }

    /// Round 8 card AA: each long Now Playing line waits 1.5 s, scrolls once, then all rest 8 s.
    /// The title goes first, then the artist; a line that fits never takes a turn.
    @Test func longNowPlayingLinesScrollOnceEachInTurn() throws {
        let widths = [258.0, 166.5, 73.3]
        let room = Labels.nowRoom(art: true)
        #expect(room == 141.4 && Labels.nowRoom(art: false) == 284)
        let titleScroll = Labels.nowScrollSeconds(width: 258), artistScroll = Labels.nowScrollSeconds(width: 166.5)
        #expect(abs(titleScroll - 286.0 / 28) < 1e-9)  // the text and the 28 point gap, at 28 points a second
        let titleTurn = Labels.nowTurn(width: 258)
        #expect(abs(titleTurn - (1.5 + titleScroll + 8)) < 1e-9)
        func at(_ t: Double) -> Labels.NowScroll? { Labels.nowScroll(widths: widths, room: room, at: t) }
        #expect(at(0) == .init(line: 0, shift: 0))  // the wait
        #expect(at(1.4) == .init(line: 0, shift: 0))
        let half = try #require(at(1.5 + titleScroll / 2))
        #expect(half.line == 0 && abs(half.shift - 0.5) < 1e-9)
        #expect(at(1.5 + titleScroll + 1) == .init(line: 0, shift: 0))  // the rest
        let artist = try #require(at(titleTurn + 1.5 + artistScroll / 2))
        #expect(artist.line == 1 && abs(artist.shift - 0.5) < 1e-9)
        let total = titleTurn + Labels.nowTurn(width: 166.5)
        #expect(at(total + 0.5) == .init(line: 0, shift: 0))  // the turns start again
        // With no cover there is room for all, so nothing scrolls.
        #expect(Labels.nowScroll(widths: widths, room: Labels.nowRoom(art: false), at: 5) == nil)
        #expect(Labels.nowScroll(widths: [60, 166.5], room: room, at: 0)?.line == 1)
    }

    /// CLA-141, card BF.2: the Status row (360) and Activation's row (361, 362).
    @Test func theStatusRowAndActivationRow() {
        var s = AppState.silver
        #expect(Labels.statusRow(in: s) == .init(label: "Status", value: "Not activated", grayValue: true))
        s.activated = true
        #expect(Labels.statusRow(in: s) == .init(label: "Status", value: "Activated"))  // no info: no chevron
        s.activation = .active(ActiveInfo(email: "s***@example.com", since: 1_795_014_000, macs: 1, limit: 2))
        #expect(Labels.statusRow(in: s) == .init(label: "Status", value: "Activated", opens: true))
        var phone = AppState(platform: .phone)  // card CX: Report a Problem in its place
        phone.activation = s.activation
        #expect(Labels.statusRow(in: phone) == .init(label: "Report a Problem", opens: true))
        #expect(Labels.title(.activation, in: s) == "Activation")
        let row = Labels.row(.activatedAs, on: .activation, in: s)
        #expect(row.label == "s***@example.com" && row.detail.hasPrefix("Activated on ") && row.detail.hasSuffix(" 2026 · 1 of 2 Macs"))
        s.activation = .active(ActiveInfo(email: "s***@example.com"))
        #expect(Labels.row(.activatedAs, on: .activation, in: s) == .init(label: "s***@example.com"))
    }

    /// CLA-220: a playlist in Cover Flow says "Playlist" under its name and in its song panel;
    /// an album keeps its artist. The word is a label, not data other screens read.
    @Test func aCoverFlowPlaylistSaysPlaylist() {
        #expect(Labels.coverFlowLine(Album(id: "applemusic:playlist:p", name: "Chill")) == "Playlist")
        #expect(Labels.coverFlowLine(Album(id: "spotify:album:1", name: "Aja", artist: "Steely Dan")) == "Steely Dan")
        #expect(Labels.coverFlowLine(Album(id: "spotify:album:2", name: "Aja")) == "")
        var s = sampleState()
        s.words = .appleMusic
        s.library.append(Playlist(id: "applemusic:playlist:p", name: "Chill", tracks: []))
        #expect(Labels.panel("applemusic:playlist:p", in: s).album == "Chill")
        #expect(Labels.panel("applemusic:playlist:p", in: s).artist == "Playlist")
    }
}
