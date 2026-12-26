import Foundation

public struct Track: Equatable, Sendable {
    public var id: String  // Spotify URI
    public var title: String
    public var artist: String
    public var duration: Double  // seconds
    /// The album cover's Spotify image file ID (hex), or nil when the track has none.
    public var coverID: String?
    /// The large cover (about 640 px), for the main menu's large covers. Nil when there is none.
    public var largeCoverID: String?
    /// The album, for the Albums menu. Nil when Spotify does not give it.
    public var album: Album?
    /// The disc and the track's place on it, from 1. Nil when Spotify does not give them.
    public var disc: Int?, number: Int?
    /// Card CR: a local song whose file is not on this Mac now (moved, or on a drive that is
    /// not connected). Its row is gray, a press shows a toast, and play skips it.
    public var missing: Bool
    /// CLA-195: each artist of the song with its ID, in the order of `artist` (Spotify only;
    /// empty elsewhere). The Spotify Artists screen is made from them.
    public var artists: [ArtistRef]
    /// CLA-367 PR 3: the read could not say whether the song has a cover: it has no cover ID,
    /// and the catalog read that finds it was skipped (no network) or failed. Only such a song
    /// keeps a cover ID known before (`AppState.keepingKnownCovers`, the remembered cover IDs);
    /// an answered "no cover" (false) clears it. Not a change of the song: `==` leaves it out,
    /// so a list read again offline does not look changed. Not saved (`ResumeSpot` keeps IDs only).
    public var coverUnknown: Bool

    public init(
        id: String, title: String, artist: String, duration: Double, coverID: String? = nil,
        album: Album? = nil, disc: Int? = nil, number: Int? = nil, largeCoverID: String? = nil,
        missing: Bool = false, artists: [ArtistRef] = [], coverUnknown: Bool = false
    ) {
        self.missing = missing; self.artists = artists
        self.id = id; self.title = title; self.artist = artist; self.duration = duration
        self.coverID = coverID.flatMap { $0.isEmpty ? nil : $0 }
        self.largeCoverID = largeCoverID.flatMap { $0.isEmpty ? nil : $0 }
        self.album = album
        self.disc = disc.flatMap { $0 > 0 ? $0 : nil }
        self.number = number.flatMap { $0 > 0 ? $0 : nil }
        self.coverUnknown = coverUnknown && self.coverID == nil  // a song with a cover ID knows it
    }

    /// Every field but `coverUnknown` (CLA-367 PR 3): whether a read could find the cover is no
    /// change of the song.
    public static func == (a: Track, b: Track) -> Bool {
        a.id == b.id && a.title == b.title && a.artist == b.artist && a.duration == b.duration
            && a.coverID == b.coverID && a.largeCoverID == b.largeCoverID && a.album == b.album
            && a.disc == b.disc && a.number == b.number && a.missing == b.missing && a.artists == b.artists
    }
}

/// CLA-195: one artist of a song: its ID (like `spotify:artist:<id>`) and its name.
public struct ArtistRef: Equatable, Sendable {
    public var id: String, name: String
    public init(id: String, name: String) { self.id = id; self.name = name }

    /// The bridge's `artist_uris` and `artist_names`: each joined with U+001F, in step. An
    /// entry with no ID or no name is left out.
    public static func list(uris: String?, names: String?) -> [ArtistRef] {
        let split = { (text: String?) in (text ?? "").split(separator: "\u{1F}", omittingEmptySubsequences: false) }
        return zip(split(uris), split(names)).compactMap { id, name in
            id.isEmpty || name.isEmpty ? nil : ArtistRef(id: String(id), name: String(name))
        }
    }
}

/// An album, as a liked song names it.
public struct Album: Equatable, Hashable, Sendable {
    public var id: String  // Spotify URI, like "spotify:album:<id>"
    public var name: String
    /// The album's artists, joined with ", ". Nil when Spotify gives none.
    public var artist: String?

    public init(id: String, name: String, artist: String? = nil) {
        self.id = id; self.name = name
        self.artist = artist.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// True for an album URI. A song list of an album (`Screen.tracks` with this ID) shows the
    /// album's songs from Liked Songs.
    public static func isID(_ id: String) -> Bool {
        id.hasPrefix("spotify:album:") || id.hasPrefix("applemusic:album:") || id.hasPrefix(LocalID.albumPrefix)
    }

    /// The songs of album `id` among `tracks`, in disc and track order. Songs with no number
    /// keep their order, after the numbered ones of their disc.
    public static func songs(_ id: String, in tracks: [Track]) -> [Track] {
        let songs = tracks.enumerated().filter { $0.element.album?.id == id }
        let order = { (e: (offset: Int, element: Track)) in (e.element.disc ?? 1, e.element.number ?? Int.max, e.offset) }
        return songs.sorted { order($0) < order($1) }.map(\.element)
    }

    /// The album from the bridge's fields, where "" means missing. Nil with no album URI.
    public static func from(id: String?, name: String?, artist: String?) -> Album? {
        guard let id, !id.isEmpty else { return nil }
        return Album(id: id, name: name ?? "", artist: artist)
    }
}

extension Album {
    /// CLA-250: a song joins a library album when the album's name and the song's artist give
    /// the same key as the library album's name with its artist or one of its songs' artists
    /// (case and accents aside).
    static func joinKey(_ name: String, _ artist: String) -> String {
        SortKey(name).name + "\u{1F}" + SortKey(artist).name
    }

    /// Sorts names that start with a letter after the others, then by the name with no case or accents.
    struct SortKey: Comparable {
        var letter: Bool, name: String

        init(_ name: String) {
            #if DEBUG
            Self.folds?.add()  // reads off main, PR 1 (tests only): counts the folds of a sort
            #endif
            self.name = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            letter = self.name.first?.isLetter ?? false
        }

        #if DEBUG
        /// Reads off main, PR 1 (tests only, not in a release build): counts the keys made, each
        /// one fold of a name. Nil outside the test that sets it.
        @TaskLocal static var folds: FoldCount?
        #endif

        static func < (a: SortKey, b: SortKey) -> Bool { (a.letter ? 1 : 0, a.name) < (b.letter ? 1 : 0, b.name) }
    }

    /// The letter that an album name sorts under, as Cover Flow's letter jump shows it: the
    /// first letter in capitals, with no accent, or "#" for a number or a symbol.
    public static func letter(_ name: String) -> String {
        let key = SortKey(name)
        guard key.letter, let first = key.name.first else { return "#" }
        return String(first).uppercased()
    }
}

public struct Playlist: Equatable, Sendable {
    /// Spotify URI. Liked Songs uses `Playlist.likedSongsID`.
    public var id: String
    public var name: String
    /// Empty until the tracks are read. `AppState.loadedTracks` says which playlists are read.
    public var tracks: [Track]
    /// From the playlist list, so it is known before the tracks are read.
    public var trackCount: Int
    /// CLA-220: the playlist's own cover from the playlist list (Apple Music), about 300 px,
    /// and a large one, about 640 px, as `Track.coverID` and `Track.largeCoverID`. Nil when
    /// the service gives none that `CoverURL` allows.
    public var coverID: String?
    public var largeCoverID: String?
    /// CLA-254: `coverID` is not the playlist's own picture but its first song's, which the
    /// library found when the list was read. Songs read later win over it.
    public var coverFromSong = false

    public static let likedSongsID = "liked"

    /// CLA-254: the cover of the first song that has one, small and large, for a playlist with
    /// no own picture. Nil for no songs or no song with a cover.
    public static func songCover(_ tracks: [Track]) -> (small: String, large: String?)? {
        guard let song = tracks.first(where: { $0.coverID != nil }), let small = song.coverID else { return nil }
        return (small, song.largeCoverID)
    }
    /// A reread's song cover: as `songCover`, but songs that came with no cover at all (offline,
    /// the catalog read was skipped or failed) keep the `known` cover. An empty playlist has none.
    public static func songCover(_ tracks: [Track], known: (small: String, large: String?)?) -> (small: String, large: String?)? {
        guard !tracks.isEmpty else { return nil }
        return songCover(tracks) ?? known
    }
    /// Build 131: as `songCover(_:known:)`, and a song whose cover the read could not say
    /// (`coverUnknown`, a start with no network) gives its `remembered` cover. The first song with
    /// a cover, found or remembered, wins.
    public static func songCover(_ tracks: [Track], known: (small: String, large: String?)?,
                                 remembered: (String) -> (small: String, large: String?)?) -> (small: String, large: String?)? {
        guard !tracks.isEmpty else { return nil }
        for t in tracks {
            if let small = t.coverID { return (small, t.largeCoverID) }
            if t.coverUnknown, let cover = remembered(t.id) { return cover }
        }
        return known
    }
    /// The songs of the library's albums, each carrying its album (Apple Music only, where
    /// Albums and Cover Flow show the library's own albums, as the Music app's Library does). It is never a Playlists row, a play context or a playlist count.
    public static let libraryID = "library:all"

    /// All songs of the library, for the Songs row (Apple Music only, card BN), in title order
    /// (`Track.titleOrder`). It is never a Playlists row or a playlist count.
    public static let songsID = "library:songs"
    /// CLA-223: the Songs setting All (Apple Music): the library's songs and every playlist's
    /// songs, each song once, in title order. The Songs row opens it and Shuffle Songs plays it.
    /// It is never a Playlists row, a search result, a Cover Flow cover or a playlist count; the
    /// `Library` builds it and the player plays it as one list.
    public static let allSongsID = "library:everything"
    /// An artist's songs, for a row of the Artists screen (card BN): its ID from the `Library`.
    public static func isArtistID(_ id: String) -> Bool {
        id.hasPrefix("applemusic:artist:") || id.hasPrefix("spotify:artist:") || id.hasPrefix(LocalID.artistPrefix)
    }

    /// The list is not a playlist: Liked Songs, the whole library, all songs, an artist or an album.
    public static func isHidden(_ id: String) -> Bool {
        id == likedSongsID || id == libraryID || id == songsID || id == allSongsID || isArtistID(id) || Album.isID(id)
    }

    /// Names in list order (card BN): numbers and symbols first, then A to Z, with no regard to
    /// case or accents, and a leading "The " left out, so "The Lowlights" sorts under L.
    public static func nameOrder(_ a: String, _ b: String) -> Bool { Album.SortKey(dropThe(a)) < Album.SortKey(dropThe(b)) }

    /// `items` in `nameOrder` of `name`, equal names in their order. Reads off main, PR 1: one
    /// key (one fold) per item, made before the sort, where the sort with `nameOrder` folds two
    /// names at each compare (Jason's 141 log: "order 25 ms" for 775 songs).
    public static func byName<T>(_ items: [T], _ name: (T) -> String) -> [T] {
        byName(items, name) { _, _ in false }
    }

    /// As `byName`, and `then` orders the items with equal names before their order in `items`.
    static func byName<T>(_ items: [T], _ name: (T) -> String, then: (T, T) -> Bool) -> [T] {
        let keyed = items.enumerated().map { (key: Album.SortKey(dropThe(name($0.element))), offset: $0.offset, item: $0.element) }
        return keyed.sorted { a, b in
            if a.key != b.key { return a.key < b.key }
            if then(a.item, b.item) { return true }
            if then(b.item, a.item) { return false }
            return a.offset < b.offset
        }.map(\.item)
    }
    static func dropThe(_ name: String) -> String {
        name.lowercased().hasPrefix("the ") && name.count > 4 ? String(name.dropFirst(4)) : name
    }

    public init(
        id: String, name: String, tracks: [Track], trackCount: Int? = nil, coverID: String? = nil, largeCoverID: String? = nil,
        coverFromSong: Bool = false
    ) {
        self.id = id; self.name = name; self.tracks = tracks; self.trackCount = trackCount ?? tracks.count
        self.coverID = coverID; self.largeCoverID = largeCoverID; self.coverFromSong = coverFromSong
    }
}

public enum Screen: Equatable, Sendable {
    /// `tracks` shows a playlist, Liked Songs, or all songs of an album (`Album.isID`).
    /// `albums` lists the albums in Liked Songs. `coverFlow` shows the same albums as covers,
    /// one at a time: `Frame.sel` is the index of the album in the middle. `albumPanel` is
    /// the song panel that a Cover Flow cover turns into: all songs of the album (CLA-46).
    case login, auth, main, playlists, albums, tracks(playlist: String), settings, confirm, about, now, coverFlow
    case albumPanel(album: String)
    /// The first launch setup (Round 13), in order: `hello` (card AT), `color` (AW), then
    /// `login`, `auth`, `loginFailed` and `loggedIn` (AX), `spotifyApp` (BB, only when the Spotify app is missing) and
    /// `yourMusic` (AY, the first library read). BB also shows at a later launch when the
    /// Spotify app is missing.
    case hello, color, spotifyApp, yourMusic
    /// CLA-196 (Jason 12-03): "Pick Your myPod", Classic or Nano, between Hello and the color
    /// step. Only with `AppState.bodyOn`.
    case pickBody
    /// The login (card AX, changes 171 and 175): it failed, or it worked. `loggedIn` shows for
    /// `AppState.beatTime`, then the next step opens. Every login uses them, not only setup.
    case loginFailed, loggedIn
    /// The login worked, but the account is not Spotify Premium (card AX, screen 135). Clasify
    /// needs Premium to play. "Check again" logs in again with the stored login.
    case premium
    /// Card BM: the music service pick of the first run, after the color pick (257), and
    /// Apple Music's screen after a "Don't Allow" in the macOS prompt (258).
    case pickMusic, accessOff
    /// About's Licenses list, and the text of license `License.all[i]` with the names of the
    /// parts under it (card BF, change 213).
    case licenses, license(Int)
    /// The library's artists (Apple Music, card BN). An artist's songs show on `tracks`.
    case artists
    /// Card BI v2: the one warning on day 27 of a beta (change 233), and its end on day 30 (234).
    case betaSoon, betaEnded
    /// Card BV (CLA-125, change 312): a newer beta is out. It shows once for each new build.
    case betaNew
    /// CLA-128: setup's Activate step, before Your Music. Its words and rows follow `activation`.
    case activate
    /// CLA-141, card BF.2 (change 361): About > Activation, one row with the masked email.
    case activation
    /// CLA-179, card CR: On This Mac, and the Music app library has no song that can play.
    /// It takes the main menu's place.
    case noSongs
    /// CLA-183, card CS: Search on the device. Its rows are `AppState.searchResults`.
    case search
    /// Paid flow, spec D (Jason 02:00 JST 12-07): a launch build played its free songs
    /// (`AppState.payGated`) and a song was to start. It opens over the screen that shows;
    /// MENU closes it. Its state is `AppState.payStep`.
    case pay
    /// CLA-347 (Jason "ok" 22:48 JST 12-15): Play or Shuffle Songs with list `list` not read yet
    /// (`Features.playOpensNow`, the iPhone): Now Playing at once, in its empty form, while the
    /// list reads. A loading frame like `tracks`: `readKey` is the list. When the read ends,
    /// Now Playing (`now`) takes its place with no slide; a failed or empty read goes back.
    case nowLoading(list: String)
    /// CLA-360: the iPhone's Brightness screen: one bar the wheel moves (`AppState.brightness`).
    case brightness
    /// CLA-373: one of the iPhone's Settings groups (Music, Screen, Wheel), a list of its rows.
    case settingsGroup(SettingsGroup)

    /// Screens that show a scrollable list the wheel moves through.
    public var isList: Bool {
        switch self {
        case .login, .auth, .loginFailed, .main, .playlists, .albums, .tracks, .settings, .confirm, .albumPanel, .color, .pickBody,
            .spotifyApp, .premium, .licenses, .pickMusic, .accessOff, .artists, .betaSoon, .betaEnded, .betaNew, .activate, .activation, .noSongs, .search,
            .settingsGroup:
            true
        case .about, .now, .coverFlow, .hello, .yourMusic, .loggedIn, .license, .pay, .nowLoading, .brightness: false
        }
    }

    /// CLA-347: the list that the empty Now Playing reads (`nowLoading`), else nil.
    public var nowLoadingList: String? {
        if case .nowLoading(let list) = self { list } else { nil }
    }

    /// The list that this screen's song rows play from: a playlist, Liked Songs or an album.
    /// Nil on screens with no song rows.
    public var songList: String? {
        switch self {
        case .tracks(let id), .albumPanel(let id): id
        default: nil
        }
    }
}

/// How a screen change moves. Most changes push: the new screen slides in from one side.
public enum NavMove: Equatable, Sendable {
    case push
    /// Between the main menu and Cover Flow: the menu opens like two doors (card AE, change 82).
    case doors
    /// Between Cover Flow and the song panel: the cover turns over (card AF).
    case flip
    /// Between the song panel and Now Playing: the cover flies to its place (card AH).
    case fly
    /// The iPhone first run's exit: "Music" and the silk fade out, the main menu fades in. No slide.
    case fade
}

/// One entry on the navigation stack.
public struct Frame: Equatable, Sendable {
    public var screen: Screen
    public var sel = 0, off = 0
    public var loading = false, error = false
    public var token = 0
    /// CLA-190: the engine's error number of this screen's failed read (`.readFailed`).
    public var failStatus: Int32?

    public init(screen: Screen, loading: Bool = false, token: Int = 0) {
        self.screen = screen; self.loading = loading; self.token = token
    }
}

/// A selectable list row. Skins map rows to labels and values.
public enum Row: Equatable, Sendable {
    case logIn, nowPlaying, coverFlow, playlists, albums, likedSongs, shuffleSongs, settings
    case playlist(String), album(String), track(String)
    /// Card BN (Apple Music): the main menu's Artists and Songs, and one artist by its ID.
    case artists, songs, artist(String)
    case shuffle, repeatMode, skin, deviceColor, clicker, menuBar, about, logOut
    /// CLA-224: the iPhone's "Lock Screen" row, after Clicker.
    case lockScreen
    /// CLA-272: the iPhone's "Audio Quality" row, after Lock Screen.
    case audioQuality
    /// CLA-227: the iPhone's "Screen" row, before Clicker: Blue or White (`ScreenGlass`).
    case screenGlass
    /// CLA-360: the iPhone's "Brightness" row, after Screen, before Screen On. It opens `Screen.brightness`.
    case brightness
    /// The iPhone's wheel color row, "Color", the first row of Settings › Wheel (CLA-373): `WheelColor`.
    case wheelColor
    /// The iPhone's "Haptics" row, the last of Settings › Wheel (Designer 3's haptics test build
    /// spec, Jason 12-19): `HapticsLevel`.
    case haptics
    /// CLA-373: the iPhone's group rows in Settings (Music, Screen, Wheel). Each opens
    /// `Screen.settingsGroup`.
    case settingsGroup(SettingsGroup)
    /// CLA-226: the iPhone's "Screen On" row (was "Keep Screen On"), after Screen, before Clicker. Off or While Playing.
    case keepScreenOn
    /// CLA-223: the Library setting (CLA-250: was "Songs"), "All" (the default) or "Library Only"
    /// (`AppState.songsScope`).
    case songsScope
    /// CLA-365: the iPhone's "Offline Mode" row, after Library, before Cover Flow: On or Off.
    case offlineMode
    /// CLA-220: the Cover Flow setting, "Albums Only" or "All" (`coverFlowShows`).
    case coverFlowShows
    /// CLA-259: the Artists setting, "My Songs" or "Popular" (`AppState.artistShows`).
    case artistShows
    /// CLA-196 (Jason 12-03): the Body row, above Color, only with `bodyOn`.
    case body
    /// CLA-196: a body on Pick Your myPod.
    case pickBody(DeviceBody)
    /// Card BM, change 256: the active music service, first in Settings.
    case service
    case cancel, confirmLogOut
    /// Paid flow, launch build: the last row of Settings, "Sign in" while this Mac is not
    /// joined and "Sign out" when it is (in place of "Log out"), and the confirm's "Sign out".
    case signIn, signOut, confirmSignOut
    /// Rows of the login (card AX): open the browser again while it waits (170), and try
    /// again after a failed login (171). `cancel` stops the login.
    case openBrowser, tryAgain
    /// The Spotify App screen's row (card BB): opens the Spotify download page in the browser.
    case getSpotifyApp
    /// Rows of the Premium screen (card AX, screen 135): log in again with the stored login,
    /// open Spotify's Premium page in the browser, and forget the login.
    case checkPremium, getPremium, premiumLogOut
    /// Card BM: a service on Pick Your Music (257), "Open Settings" (258), "Use Spotify" (262).
    case pickService(MusicService), openPrivacy, useSpotify
    /// Card CR: "Check again" reads the Music app library again; "Pick Your Music" opens that screen.
    case checkLibrary, pickYourMusic
    /// CLA-183, card CS: the main menu's Search row, and a song found by Search with the list
    /// it plays in. Found artists, albums and playlists use `artist`, `album` and `playlist`.
    case search, foundSong(String, list: String)
    /// A row of the setup screen `color` (card AW).
    case color(DeviceColor)
    /// A row of the Licenses list: license `License.all[i]` (card BF, change 213).
    case license(Int)
    /// Card BI v2: the beta screens' rows. "Get New Beta" opens the download page, "Later"
    /// closes the warning, and "Quit" quits the app (changes 233 and 234).
    case getNewBeta, later, quit
    /// CLA-128, card BW: the Activate rows. "Open browser" (319), "Open browser again" and
    /// "Cancel" (320), "Send again" and "Use another email" (321, 322), "Check again" (322,
    /// 325, 326) and "Try again" (324, 327).
    case openActivate, openActivateAgain, cancelActivate, sendAgain, useAnotherEmail, checkMail, tryActivateAgain
    /// CLA-141, card BF.2: the one row of Activation: the masked email, the date and the Macs.
    /// A press does nothing.
    case activatedAs
}

/// Paid flow, spec D: the pay screen. `join`: "Join myPod". `failed`: the page did not open,
/// with "That didn't work." under the pill. `waiting`: the browser is open and the app checks.
/// `joined`: "It's yours." for `payJoinedBeat`. A paid account has no Mac limit (a new Mac
/// replaces the least used one), so there is no "Three Macs" step (Jason 17:02 JST 12-07).
public enum PayStep: Equatable, Sendable {
    case join, failed, waiting, joined
}

/// The Mac App Store version: how a StoreKit purchase or restore ended. `pending`: Ask to Buy
/// waits for a parent; the answer comes later. `notFound`: a restore found no purchase.
public enum PurchaseResult: Equatable, Sendable {
    case owned, canceled, pending, failed, notFound
}

/// CLA-128: where this Mac's activation stands, as the server last said.
public enum Activation: Equatable, Sendable {
    /// Not activated: the Activate step shows in setup.
    case locked
    /// Mail number `mail` went to `email`; the server waits for the click on its link. The
    /// email lives in memory only: never saved, never logged.
    case waiting(email: String, mail: Int)
    /// Active. The info is in the answers of a newer server (CLA-141); an old one sends none.
    case active(ActiveInfo? = nil)
    /// The beta cap is reached: no new accounts now.
    case full
    /// The server turned this account off.
    case off
    /// The mail limit is hit: try again later.
    case mailBusy
    /// Card BW, 327: no answer from our server.
    case offline

    /// The server's answer (server/, `/v1/status` and `/v1/start`) as an `Activation`. No
    /// answer, a status code outside 200 to 299, or an unknown answer is `.offline`.
    public init(status: Int, json: [String: Any]?) {
        guard (200..<300).contains(status), let json else { self = .offline; return }
        switch json["state"] as? String {
        case "locked": self = .locked
        case "waiting":
            if let email = json["email"] as? String, let mail = json["mail"] as? Int { self = .waiting(email: email, mail: mail) } else { self = .offline }
        case "active":
            // The server's times are milliseconds (Date.now()); ActiveInfo keeps seconds.
            let ms = (json["since"] as? Double) ?? (json["since"] as? Int).map(Double.init)
            let info = ActiveInfo(email: json["email"] as? String, since: ms.map { $0 / 1000 },
                                  macs: json["macs"] as? Int, limit: json["limit"] as? Int, account: json["account"] as? String)
            self = .active(info == ActiveInfo() ? nil : info)
        case "full": self = .full
        case "off": self = .off
        case "busy": self = .mailBusy
        default: self = .offline
        }
    }
}

extension Activation {
    public var isActive: Bool { if case .active = self { true } else { false } }
    /// CLA-97: the account ID of an active Mac, for the beta events.
    public var account: String? { if case .active(let info) = self { info?.account } else { nil } }
}

/// CLA-141, card BF.2: what the server says about an active Mac, for About > Activation. In
/// memory only, never saved. The email comes masked from the server ("s***@example.com").
public struct ActiveInfo: Equatable, Sendable {
    public var email: String?
    /// When this Mac became active, in seconds since 1970 (the server sends milliseconds).
    public var since: Double?
    /// Active Macs on the account, and the limit (change 362).
    public var macs: Int?, limit: Int?
    /// CLA-97: the account ID, the person of the beta events (`distinct_id`). In memory only.
    public var account: String?

    public init(email: String? = nil, since: Double? = nil, macs: Int? = nil, limit: Int? = nil, account: String? = nil) {
        (self.email, self.since, self.macs, self.limit, self.account) = (email, since, macs, limit, account)
    }

    /// The row's second line: "Activated on 19 Nov 2026 · 1 of 2 Macs", or the part that is
    /// known, or nil. The date is in `timeZone` (the Mac's), with English month names.
    public func subtitle(in timeZone: TimeZone = .current) -> String? {
        var parts: [String] = []
        if let since {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = timeZone
            f.dateFormat = "d MMM yyyy"
            parts.append("Activated on " + f.string(from: Date(timeIntervalSince1970: since)))
        }
        if let macs, let limit { parts.append("\(macs) of \(limit) Macs") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// CLA-141, card BF.2 (change 360): About's Status row.
public enum AboutStatus: Equatable, Sendable {
    /// Gray "Not activated": the gate is off in this build, or this Mac is not activated.
    case notActivated
    /// "Activated". With the server's info (and an email), the row opens Activation; with
    /// none (no connection, or an old server), it has no chevron and does not open.
    case activated(ActiveInfo?)

    public var opens: Bool { if case .activated(let info) = self { info?.email != nil } else { false } }
}

/// CLA-128, card BW: which Activate screen shows.
public enum ActivateStep: Equatable, Sendable {
    /// 319 "Join the beta", 320 the browser is open, 321 the mail is out, 322 the checks
    /// stopped after 3 minutes (CLA-146), 323 "Welcome to the beta", 324 to 327 the other answers.
    case join, browserOpen, checkMail, stopped, confirmed, mailBusy, full, off, offline
}


/// A beta build (card BI v2, CLA-96): a Developer ID signed build. It warns once on day 27 and
/// ends on day 30 after it was signed. Ad-hoc builds are not betas and never end.
public struct BetaBuild: Equatable, Sendable {
    /// When the build was signed, in `Dependencies.now` time.
    public var signed: Double
    /// The build number (CFBundleVersion), which card BV compares with the newest beta.
    public var number: Int
    /// Jason 12-06 (launch prep): a launch build, marked by the signed build's `MyPodLaunch`
    /// Info.plist key. No BETA pill, About "1.0", no day-27 warning, no day-30 end and no
    /// "A fresh beta is out" notice. The build number and its signing time stay for analytics.
    public var launch: Bool
    public init(signed: Double, number: Int = 0, launch: Bool = false) { self.signed = signed; self.number = number; self.launch = launch }

    public static let day = 86_400.0
    /// Change 233: the one warning, 3 days before the end.
    public var warnsAt: Double { signed + 27 * Self.day }
    /// Change 234: the beta ends.
    public var endsAt: Double { signed + 30 * Self.day }
}

/// The playing track, by ID, so a library reload that reorders things can't point it elsewhere.
public struct TrackRef: Equatable, Sendable {
    public var playlist: String, track: String
    public init(playlist: String, track: String) { self.playlist = playlist; self.track = track }
}

/// The playing track and its play state before a load.
/// CLA-170: a song's title and artist, as Now Playing shows them.
public struct NowWords: Equatable, Sendable {
    public var title: String, artist: String
    public init(title: String, artist: String) { self.title = title; self.artist = artist }
}

public struct BeforeLoad: Equatable, Sendable {
    public var current: TrackRef, t: Double, isPlaying: Bool
}

/// What the wheel changes on Now Playing. A center press steps through them in this order.
public enum NowMode: CaseIterable, Sendable { case volume, scrub, shuffle, repeatMode }
public enum RepeatMode: String, CaseIterable, Sendable {
    case off = "Off", all = "All", one = "One"

    /// The repeat slider on Now Playing, from left to right.
    public static let sliderOrder: [RepeatMode] = [.off, .one, .all]
}
/// CLA-223: the Songs setting, where the service has it (`LibraryWords.songsScopeRow`). It sets
/// what the Songs list shows and Shuffle Songs plays: the library's songs only (as before), or
/// those and the songs of all playlists, each once, in title order. CLA-250: its Settings row
/// is "Library" (was "Songs"): it decides Songs, Albums and Artists together. With All, Albums
/// and Cover Flow also show the albums of those playlist songs (`albumsHaveAll`). The name
/// `songsScope` and the stored key `settings.songs` stay, so users keep their choice.
public enum SongsScope: String, CaseIterable, Sendable {
    case libraryOnly = "Library only", all = "All"
    /// CLA-268 (Jason 22:20 JST 12-13): the word Settings shows. The raw value is what is saved,
    /// so it stays as it was and a saved choice loads as before.
    public var shown: String { self == .libraryOnly ? "Library Only" : rawValue }
}

/// CLA-373 (Jason "Perfect. I like this one. Go build this." 03:40 JST 12-18, Designer 2's spec
/// settings-groups-build-spec.md): the iPhone's Settings groups, in the top list's order.
public enum SettingsGroup: String, CaseIterable, Codable, Sendable {
    case music, screen, wheel
}

/// CLA-227 (Jason 09:19 JST 12-14): the iPhone's Screen setting, the screens' background:
/// Blue (as built) or White. Only the background gradient changes.
/// Codable: CLA-310, the lock card's content carries it.
/// The iPhone's Wheel setting (Jason "Go with A and build" 03:31 JST 12-18, Designer 2's spec
/// wheel-color-build-spec.md): the click wheel's ring color, in the row's order. Black is today's wheel.
public enum WheelColor: String, CaseIterable, Codable, Sendable {
    case black = "Black", silver = "Silver", red = "Red", burgundy = "Burgundy", midnight = "Midnight"
    case deepBlue = "Deep Blue", cosmicOrange = "Cosmic Orange"
    /// The next color in the row's order, then back to Black.
    public var next: WheelColor {
        let all = Self.allCases
        return all[((all.firstIndex(of: self) ?? 0) + 1) % all.count]
    }
}

/// The iPhone's Haptics setting (Designer 3's haptics-test-build-spec.md, Jason 👍 00:48 JST
/// 12-19, a test build): how strong the wheel's and the buttons' taps are, in the row's order.
/// Light is today's feel (`HapticFeel`, Jason 00:50 JST 12-19); Off has no taps. The Clicker setting is the sound only.
public enum HapticsLevel: String, CaseIterable, Sendable {
    case off = "Off", light = "Light", medium = "Medium", strong = "Strong"
    /// The next level in the row's order, then back to Off.
    public var next: HapticsLevel {
        let all = Self.allCases
        return all[((all.firstIndex(of: self) ?? 0) + 1) % all.count]
    }
}

public enum ScreenGlass: String, CaseIterable, Codable, Sendable {
    case blue = "Blue", white = "White"
    public var next: ScreenGlass { self == .blue ? .white : .blue }
}

/// The Pocket skin's body color (round 8, card Z). The Settings row goes Silver, Black, then Silver again.
/// Black first: the top row on the Color step, and first in the Settings Color loop (Jason 16:54 JST
/// 11-22). Saved by raw value, so the order changes nothing saved.
/// CLA-196 (Jason 12-03): Pink, Blue, Green and Red are the nano's only (`DeviceBody.colors`).
public enum DeviceColor: String, CaseIterable, Sendable {
    case black = "Black", silver = "Silver", pink = "Pink", blue = "Blue", green = "Green", red = "Red"
}

/// CLA-196 (Jason 12-03): the device's body, the Settings "Body" row. Only with the test flag
/// `body.on` (`AppState.bodyOn`); with it off the device is the classic.
public enum DeviceBody: String, CaseIterable, Sendable {
    case classic = "Classic", nano = "Nano"

    /// The body's colors, in the Color row's and the color step's order.
    public var colors: [DeviceColor] { self == .classic ? [.black, .silver] : DeviceColor.allCases }
}

extension DeviceColor {
    /// The color on the classic: itself, or Black for a Nano-only color (Jason 01:22 JST 12-04).
    public var onClassic: DeviceColor { DeviceBody.classic.colors.contains(self) ? self : .black }
}

/// The Mac's battery, shown in the title bar (round 7, card Y).
public struct Battery: Equatable, Sendable {
    /// From 0 (empty) to 1 (full).
    public var level: Double
    /// The battery is charging now.
    public var charging: Bool
    /// The Mac runs on power from the adapter. It can be on power and not charging, when the
    /// battery is full or macOS holds the charge.
    public var onPower: Bool

    public init(level: Double, charging: Bool, onPower: Bool) {
        self.level = min(max(level, 0), 1); self.charging = charging; self.onPower = onPower
    }

    /// Below 20%, the level shows in red.
    public var low: Bool { level < 0.2 }
}

public enum Skin: String, CaseIterable, Sendable { case pocket = "Pocket", aqua = "Aqua", dark = "Dark" }

/// CLA-220: what Cover Flow shows, where the service has the playlists' covers
/// (`LibraryWords.coverFlowPlaylists`): the albums only, or the albums and the playlists.
public enum CoverFlowShows: String, CaseIterable, Sendable {
    case albumsOnly = "Albums only", all = "All"
    /// CLA-268: the word Settings shows; the saved raw value stays (`SongsScope.shown`).
    public var shown: String { self == .albumsOnly ? "Albums Only" : rawValue }
}

/// CLA-259 (Jason 19:41 JST 12-13): what an artist opens as, where the service has the Artists
/// setting (`LibraryWords.artistShowsRow`): the person's own songs of the artist (as before), or
/// the artist's popular songs from the catalog (`Playlist.popularArtistID`).
public enum ArtistShows: String, CaseIterable, Sendable {
    case mySongs = "My songs", popular = "Popular"
    /// CLA-268 (Jason 22:19 JST 12-13): the word Settings shows; the saved raw value stays
    /// (`SongsScope.shown`).
    public var shown: String { self == .mySongs ? "My Songs" : rawValue }
}

extension CaseIterable where Self: Equatable {
    var next: Self {
        let all = Array(Self.allCases)
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }
}

public struct AppState: Equatable, Sendable {
    public var stack = [Frame(screen: .login)]
    public var tok = 0
    /// Bumped on every track load; engine callbacks echo it back.
    public var playGen = 0
    /// The last seek: its target, when it was sent, and its generation. The engine can still
    /// report a position from an earlier seek with the new generation. During a fast scrub,
    /// that old position made the diamond jump back, so `.position` ignores it for a short time.
    public var seekTarget: Double = 0
    public var seekAt: Double = 0
    public var seekGen = -1
    /// The track of the last seek. A seek near the end can move to the next track in the same
    /// generation, and the filter must not hold back that track's positions.
    public var seekTrack: String?
    /// Bumped on every login attempt; `.authDone` echoes it back.
    public var authAttempt = 0
    /// Token of a shuffle list load (`shuffleList`) that starts Shuffle Songs when it finishes.
    public var shuffleToken: Int?
    /// True when Shuffle Songs opened the shuffle list's loading frame itself (from the row or
    /// Play): Now Playing then takes that frame's place, so MENU goes back to where the person
    /// pressed (Jason 12-09). False when the person opened the list and pressed Play while it loads.
    public var shuffleTakesFrame = false
    /// CLA-173: Play on a playlist or album that was not read yet opens its list with its
    /// loading look. When the read with this token ends on top, Now Playing takes that frame's
    /// place and `startList` starts. Only one start waits: Shuffle Songs and a list start each
    /// clear the other, so the newer one wins.
    public var startToken: Int?
    public var startList = ""
    /// The start waits on Cover Flow's covers, with no frame: the album reads behind them. Any
    /// other input cancels it. A failed read shows a toast and stays on the covers.
    public var startOnCovers = false
    /// CLA-247: when Cover Flow, which shows the playlists, opened while the playlist list had
    /// never been read and its read was running: the open holds in its loading look until the
    /// list answers, or until `coverFlowHoldLimit` after this time. nil when no open holds.
    public var coverFlowHoldAt: Double?
    /// CLA-247: the longest that a Cover Flow open waits for the playlist list, in seconds.
    public static let coverFlowHoldLimit = 1.5
    /// CLA-335 (Jason "Ok" 12-15, A): the open also waits for the All list (CLA-250), which was
    /// never read and whose read runs; then it waits at most `coverFlowAllHoldLimit`.
    public var coverFlowHoldForAll = false
    /// CLA-335 (CTO on #898): the All read (its `artReads` token) that already held an open. One
    /// wait per read: a slow read holds the first open only; a later open shows at once.
    public var coverFlowAllHoldRead: Int?
    /// CLA-335: the longest that a Cover Flow open waits for the All list, in seconds.
    public static let coverFlowAllHoldLimit = 3.0
    /// The time at which the Cover Flow hold ends with no answer; nil when no open holds.
    public var coverFlowHoldEnd: Double? {
        coverFlowHoldAt.map { $0 + (coverFlowHoldForAll ? Self.coverFlowAllHoldLimit : Self.coverFlowHoldLimit) }
    }
    public var signedIn = false
    /// The first launch setup ended once. Saved with the settings, so later launches skip
    /// Hello, the color pick and the first library read.
    public var setupDone = false
    /// The Spotify app is on this Mac, as the app last found it. Nil before the first check:
    /// setup then counts it as there, so that a slow check does not stop it.
    public var spotifyApp: Bool?
    /// Pick Your Music lists Apple Music first, because the Spotify app was not found (or not
    /// checked yet) when the screen opened (CLA-103). Set only when the screen opens, so the order stays the same
    /// while it shows and after MENU back to it. Not saved.
    public var appleMusicFirst = false
    /// This build is a beta (card BI v2), as the app read it from its signature. Nil for an
    /// ad-hoc build: it shows no BETA tag and never ends.
    public var beta: BetaBuild?
    /// The signing time of the beta whose warning showed (change 233: once). Saved with the
    /// settings, so a new beta warns again.
    public var betaWarned: Double?
    /// Card BV (change 312): the newest beta build that any check found, also a late one.
    /// Saved with the settings, so a later launch shows its notice at once ("never miss").
    public var newBeta: Int?
    /// Card BV (change 312): the newest beta build whose notice showed. Saved with the
    /// settings, so the notice shows once for each build.
    public var betaNoticed: Int?
    /// `newBeta` and `betaNoticed` came from the launch feed. A build of the other kind starts
    /// them again, so a beta's numbers never show or hide a launch build's notice (Codex on #605).
    public var noticeLaunch = false
    /// Card BV: the build whose notice may show on this launch: the saved one at launch, or the
    /// check's answer when it came before the first key or wheel turn. Not saved.
    public var newBetaNow: Int?
    /// The user pressed a key or turned the wheel on this launch. A later answer of the beta
    /// check then shows nothing; it is only saved (change 312). Not saved.
    public var touched = false
    /// The day-27 warning (233) showed on this launch, so the notice does not (313). Not saved.
    public var betaWarnedNow = false
    /// The notice showed on this launch: a newer answer shows nothing more. Not saved.
    public var betaNoticedNow = false
    /// CLA-140: this Mac activated, as the app remembers it (UserDefaults key `activate.done`).
    /// Set by the answer `.active`, cleared by `.locked`, `.waiting` and `.off`. While this is
    /// false, the launch shows Activate before anything else (CLA-156: the gate is always on).
    /// Log Out keeps it.
    public var activated = false
    /// Paid flow: the songs that counted on this Mac in a launch build, by ID, at most
    /// `freeSongLimit` (UserDefaults key `free.songs`). A song counts after `freeSongSeconds` of
    /// play. Kept when the Mac activates later; a beta build never adds to it.
    public var freeSongs: [String] = []
    /// Paid flow (Jason 23:50 JST 12-07): seconds of use while not joined, at most
    /// `freeTimeLimit` (UserDefaults key `free.seconds`). Only while the window shows, from the
    /// end of setup. Added at each window report (about once a minute) and when the limit passes.
    public var freeSeconds = 0.0
    /// Paid flow: the device window shows (the last `.window` report had a spot). Not saved.
    public var freeWindowShown = false
    /// Paid flow: the start of the use not yet in `freeSeconds`; nil while the time does not count.
    public var freeShownAt: Double?
    /// Paid flow: the pay screen's state, the song that plays after "It's yours.", and the
    /// times of the screen's open (the center hint), the wait, the next check and the unlock.
    /// None is saved.
    public var payStep = PayStep.join
    /// The Mac App Store version: the last `.failed` came from a restore that found no purchase.
    public var payNotFound = false
    public var payResume: TrackRef?
    /// Pay screen 2b: the song the screen shows as "UP NEXT" (a copy at lock time), nil for the
    /// box. Not saved.
    public var payTrack: Track?
    public var payOpenedAt = 0.0, payWaitAt = 0.0, payCheckAt = 0.0, payJoinedAt = 0.0
    /// Paid flow: one Join press, so a page URL from a press before a Cancel opens nothing.
    public var payFlow = 0
    /// Paid flow: the pay screen came from "Sign in" in Settings: Cancel goes back there.
    public var paySignIn = false
    /// Paid flow: this Mac signed out of myPod, and the server does not know it yet
    /// (`/v1/signout` had no answer). Saved (`pay.signedOut`). While it is set, the Mac is not
    /// joined, whatever the server says; the call goes again at the next start and before Join.
    public var signOutPending = false
    /// Paid flow: the status request of the last `mypod://open` key; 0 before any link.
    public var payKeyAsked = 0
    /// Paid flow: a `/v1/signout` call has no answer yet. Not saved.
    public var signOutInFlight = false
    /// Paid flow: an Open myPod key that waits for the sign-out's answer. Memory only; never
    /// saved or logged.
    public var payKeyHeld: String?
    /// Paid flow: the Join (its `payFlow`) that waits for the sign-out's answer before its page opens.
    public var payJoinHeld = 0
    /// Paid flow: the free count was filled because the server locked this paid Mac (a refund,
    /// or it was replaced), or because it signed out ("out." marks, CTO 12-08), so the pay
    /// screen says "Join myPod again to keep listening.".
    public var payRejoin: Bool { freeSongs.contains(where: isRejoinMark) }
    /// CLA-97: the first launch with setup, in `Dependencies.now` time, and the first song
    /// event went out once. Saved with the settings. A Mac set up before CLA-97 has no time.
    public var firstLaunchAt: Double?
    public var firstSongSent = false
    /// CLA-181: `hint_step` `start` went out. Saved with the settings.
    public var hintStartSent = false
    /// CLA-97: the sender takes events (`Action.analyticsOn`). Not saved. While it is off,
    /// `first_song` is not made, so the next real play makes it again (CTO 22:40 JST).
    public var analyticsOn = false
    /// CLA-163, card CE.1: the hints trial (`hints.trial`) is on, so the tour has the menu bar
    /// step (`Action.hintsTrial`). Not saved: the app sends it at start. The switch is on when
    /// it is not set, so this is on for everyone unless the switch is set off.
    public var hintsTrial = false
    /// CLA-97 (A4): `app_problem` events made in this run, at most `AppProblem.maxPerLaunch`. Not saved.
    public var problemsSent = 0
    /// CLA-97: the newest beta build that started, for `app_updated`. Saved with the settings.
    public var lastBuild: Int?
    /// CLA-97, `app_speed`: when `.launch` came, the app's start time in ms, and the event went
    /// out on this launch. Not saved.
    public var startMs: Int?, speedSent = false
    /// CLA-194: the size that the start's prefetch read (`.libraryCounted`). Not saved.
    public var libraryCount: LibraryCount? {
        get { firstStepsBox.value.libraryCount }
        set { firstStepsBox.value.libraryCount = newValue }
    }
    /// CLA-194: an `app_speed` whose first read ended before the prefetch count came.
    var heldSpeed: HeldSpeed? {
        get { firstStepsBox.value.heldSpeed }
        set { firstStepsBox.value.heldSpeed = newValue }
    }
    /// CLA-197: an `all_set` whose setup ended before the prefetch count came.
    var heldAllSet: HeldAllSet? {
        get { firstStepsBox.value.heldAllSet }
        set { firstStepsBox.value.heldAllSet = newValue }
    }
    public var launchedAt: Double? {
        get { firstStepsBox.value.speedFrom }
        set { firstStepsBox.value.speedFrom = newValue }
    }
    /// CLA-186: `first_step` (`FirstSteps`), on the heap. It holds `launchedAt` too, so AppState
    /// does not grow (the reducer stack limit).
    var firstStepsBox = Heap(FirstSteps())
    /// CLA-97: features used after midnight while the day before waits for the next position
    /// report. They go to the new day when it starts. Not saved: a quit ends the waiting day.
    public var pendingFeatures: Set<Feature> = []
    /// CLA-97: when each open 3D view opened, and view seconds that wait like `pendingFeatures`.
    /// Not saved: a quit closes the views.
    public var viewOpen: [View3D: Double] = [:], pendingViews = [0.0, 0, 0]
    /// The time up to which each open view is counted: a view open over midnight counts its part
    /// of the day before at the day change.
    public var viewCounted: [View3D: Double] = [:]
    /// CLA-162: the last window report and its time. Not saved: a quit ends it.
    public var windowSpot: WindowSpot?, windowAt: Double?
    /// CLA-97: today's use, for `day_active`. Saved with the settings.
    public var today: DayUse?
    /// CLA-97: the copy of `today` that the settings save: about once a minute (Jason 23:07 JST).
    public var savedToday: DayUse?
    /// CLA-205: when the next part of the day goes out (`.daySend`); 0 until the first. Not saved.
    public var daySendAt = 0.0
    /// CLA-205: the day (yyyymmdd) of the last `day_active` that went out in this launch; 0 for none. Not saved.
    public var dayPartSent = 0
    /// CLA-97: the last position report while playing, and the track counted last. Not saved.
    public var dayPlayAt: Double?, dayTrack: String?, dayPosition: Double?
    /// CLA-97: when the player lost control, until it comes back. Not saved.
    public var controlLostAt: Double?
    /// CLA-203: since when the Spotify app on this Mac plays while myPod is not in control, as
    /// counted so far. nil when it does not. Not saved.
    public var outsideAt: Double?
    /// CLA-203: myPod quits (`.willQuit`). A quit cannot be cancelled, so it stays true. Not saved.
    public var quitting = false
    /// CLA-203: this launch's play use, for `app_closed`. On the heap, so `AppState` grows by one
    /// pointer only (reducer stack limit). Not saved.
    var launchBox = Heap(LaunchUse())
    public var launchUse: LaunchUse {
        get { launchBox.value }
        set { launchBox.value = newValue }
    }
    /// CLA-97: the last setup step event, so the same step does not go out twice in a row. Not saved.
    public var lastSetupStep: SetupStep?
    /// CLA-143: the running login carries the activate page; Activate opens on 320. Not saved.
    public var activateHandOver = false
    /// CLA-128: this Mac's activation. The app sends the stored one before `.launch`. Not saved here.
    public var activation = Activation.locked
    /// CLA-180: why the activation server gave no answer, while `activation` is `.offline`. Not saved.
    public var activateFailure: ConnectionFailure?
    /// The newest request to the activation server; an older answer is dropped.
    public var activateRequest = 0
    /// Card BW: the newest request that a press sent. Only its "no connection" shows (327);
    /// a timer check that failed waits for the next one.
    public var activatePressed = 0
    /// Card BW: counts page opens and cancels, so a page URL that comes after Cancel or MENU is dropped.
    public var activateFlow = 0
    /// Card BW, 320: the browser page is open, and the server had sent this many mails then. nil: not on 320.
    public var activateOpenMail: Int?
    /// Card BW: the next timer check, and the end of the checks (3 minutes after the last
    /// open, send or "Check again", CLA-146). 0: no checks.
    public var activateCheckAt = 0.0, activateStopAt = 0.0
    /// CLA-146: the request on its way to the server, and when it went. 0: none.
    public var activateAsked = 0, activateAskedAt = 0.0
    /// Card BW, 323: when "Welcome to the beta" showed. Your Music follows after `activateBeat`.
    public var activatedAt = 0.0

    /// Card BW: a `.tick` is due on the Activate screen: the 1.5 s beat ended, a timer check
    /// is due and none is on its way, or the 3 minutes ended. The app's ticker sends `.tick` then.
    /// Paid flow: the pay screen's next status check, or the end of "It's yours.".
    public func payDue(at now: Double) -> Bool {
        guard top.screen == .pay else { return false }
        if payStep == .joined { return now >= payJoinedAt + payJoinedBeat }
        // Codex on #635: a StoreKit wait has no server checks; Apple's answer ends it.
        if features.storePurchase { return false }
        return payStep == .waiting && now >= payCheckAt && !activateAsking(at: now)
    }

    public func activateDue(at now: Double) -> Bool {
        guard top.screen == .activate else { return false }
        if activatedAt > 0 { return now >= activatedAt + activateBeat }
        return activateStopAt > 0 && (now >= activateStopAt || (now >= activateCheckAt && !activateAsking(at: now)))
    }

    /// CLA-153: the browser shows the activate page, so myPod does not pull itself in front:
    /// the login took the tab on to it (hand-over), or 320 and 321 wait for the mail link.
    /// The confirmation (323) brings myPod back.
    public var browserLeads: Bool {
        activateHandOver || (top.screen == .activate && (activateStep == .browserOpen || activateStep == .checkMail))
            || (top.screen == .pay && payStep == .waiting)  // paid flow: the join page
    }

    /// CLA-146: a request to the server is on its way and is not yet `activateStuckAfter` old.
    public func activateAsking(at now: Double) -> Bool {
        activateAsked > 0 && now < activateAskedAt + activateStuckAfter
    }

    /// Card BW: the Activate screen that shows now.
    public var activateStep: ActivateStep {
        if activation.isActive { return .confirmed }
        if activateOpenMail != nil { return .browserOpen }
        switch activation {
        case .locked, .active: return .join
        case .waiting: return activateStopAt > 0 ? .checkMail : .stopped
        case .mailBusy: return .mailBusy
        case .full: return .full
        case .off: return .off
        case .offline: return .offline
        }
    }
    /// The device arrived at the first launch ever (card BR, change 288): until then the skin
    /// shows it turning in, and the reducer takes no input. Saved with the settings.
    public var arrived = true
    /// CLA-130: Cmd + a swipe holds the 3D device off its front (`Action.deviceTurned`). Not saved.
    public var deviceTurned = false
    /// When Hello (card AT) opened, in `Dependencies.now` time. A skin times the hello word,
    /// the center glow and the begin text from it.
    public var helloAt: Double = 0
    /// When the color pick (card AW) opened, and when the wheel first turned on it (0 before
    /// that). A skin times the fingertip dot, the hint and the center glow from them.
    public var colorAt: Double = 0, colorTurnAt: Double = 0
    /// When "You’re in" (card AX, change 175) or "Linked" on the Spotify App screen (card BB,
    /// change 174) moves on by itself. 0 when neither shows.
    public var beatUntil: Double = 0
    /// "Premium" shows on the Premium screen (card AX, screen 135): "Check again" found it,
    /// and Clasify goes on after `beatTime`.
    public var premiumFound = false
    /// When "Check again" was pressed, or Premium was found: the sync cable's light flows once
    /// from then. 0 before that.
    public var premiumAt: Double = 0
    /// Seconds that "You’re in", "Linked" and "Premium" show before the next step.
    public static let beatTime = 1.5
    /// Seconds that "You’re all set" (card AY, change 140) shows before the main menu: no hurry.
    /// Change 267: 1.5 s for `songs` 20 or fewer, 2.5 s for 100 or more, or when the count is
    /// not known.
    public static func allSetTime(songs: Int?) -> Double { 1.5 + setupPace(songs: songs) }
    /// Card AY, changes 266 and 267: a small first read goes faster. 0 for 20 songs or fewer,
    /// 1 for 100 or more, and a straight line between. 1 when the count is not known yet.
    static func setupPace(songs: Int?) -> Double {
        guard let songs else { return 1 }
        return min(max(Double(songs - 20) / 80, 0), 1)
    }
    /// The song count of the first read: its first total, or the songs it read. nil until the
    /// library gives one. It stays as it was first given, so the pace never slows down.
    public var firstReadSongs: Int?
    /// When the playlist names came during the first library read (card AY). A skin fills
    /// them in one by one from then. 0 before they come.
    public var namesAt: Double = 0
    /// How far the first library read is: `readDone` of `readTotal` songs, on `readAlbums`
    /// albums (card AY, change 188). 0 of 0 before the library knows the total.
    public var readDone = 0, readTotal = 0, readAlbums = 0
    /// The first library read ended before all its playlist names showed (card AY, change
    /// 191): "Getting your music" stays until then. 0 when it does not wait. Like every
    /// deadline that `.tick` ends, the app's ticker must check it, or `.tick` never comes.
    /// `.infinity` while the read has ended and the playlist list has not come yet (CLA-74):
    /// `.playlistsRefreshed` then sets the deadline, or ends the read.
    public var namesHold: Double = 0
    /// The names on the small screen during the first read: each fades in and rises over
    /// `nameFade`, `nameGap` after the one before it, from `nameStart` after they came. Six
    /// names have shown 2.5 s after they came (CLA-80). The 191 hold and the skin use these too.
    public static let nameStart = 0.5, nameGap = 0.34, nameFade = 0.3
    /// Change 266: seconds from when the names came until the last of `names` has shown. 1 s
    /// for `songs` 20 or fewer, up to 2.5 s for 100 or more, and never longer than the time
    /// above for that many names. The time above while the count is not known.
    public static func namesTime(names: Int, songs: Int?) -> Double {
        guard names > 0 else { return 0 }
        return min(fullNamesTime(names), 1 + 1.5 * setupPace(songs: songs))
    }
    static func fullNamesTime(_ names: Int) -> Double { nameStart + nameGap * Double(names - 1) + nameFade }
    /// Seconds that the rest takes when the count comes after the names (Apple Music gives it
    /// only at the end of the read).
    public static let lateFinish = 0.2
    /// When the names are done, in seconds after they came. `late`: the count came that many
    /// seconds after the names; nil when it came before them, or has not come. A late count
    /// moves the end to its own time, but the rest takes at least `lateFinish`, and never ends
    /// later than the old time. The 191 hold, the names and the bar all end here.
    public static func namesEnd(names: Int, songs: Int?, late: Double?) -> Double {
        guard names > 0 else { return 0 }
        let stay = namesTime(names: names, songs: songs)
        guard let late else { return stay }
        let full = fullNamesTime(names)
        if late >= full { return late }  // every name had shown
        return max(stay, min(full, late + lateFinish))
    }
    /// How far the names are, 0 to 1, `t` seconds after they came: steady until `namesEnd`.
    /// Before a late count, at the time above; after it, from there to the end. It never goes
    /// back, so the bar and the names never jump back.
    public static func namesProgress(at t: Double, names: Int, songs: Int?, late: Double?) -> Double {
        guard names > 0 else { return 1 }
        let end = namesEnd(names: names, songs: songs, late: late)
        let p: Double
        if let late, t >= late {
            let from = min(1, late / fullNamesTime(names))
            p = end > late ? from + (1 - from) * (t - late) / (end - late) : 1
        } else {
            p = t / (late == nil ? end : fullNamesTime(names))
        }
        return min(max(p, 0), 1)
    }
    /// Name `i`'s opacity, `t` seconds after the names came. The times above, made shorter in
    /// step with `namesProgress`, so the last name has shown at `namesEnd`.
    public static func nameOpacity(_ i: Int, of names: Int, at t: Double, songs: Int?, late: Double?) -> Double {
        guard names > 0 else { return 0 }
        let u = namesProgress(at: t, names: names, songs: songs, late: late) * fullNamesTime(names)
        return min(max((u - nameStart - nameGap * Double(i)) / nameFade, 0), 1)
    }
    /// When `firstReadSongs` came. 0 before.
    public var firstReadSongsAt: Double = 0
    /// Seconds from when the names came until the count came, when it came after them.
    public var namesLate: Double? {
        namesAt > 0 && firstReadSongs != nil && firstReadSongsAt > namesAt ? firstReadSongsAt - namesAt : nil
    }
    /// The playlist names that show on the small screen during the first read: up to 6.
    public var firstReadNames: [String] {
        Array(library.lazy.filter { !Playlist.isHidden($0.id) }.prefix(6).map(\.name))
    }
    /// The number of playlists, for the first read's count (change 188).
    public var playlistCount: Int {
        library.filter { !Playlist.isHidden($0.id) }.count
    }
    /// The Spotify session expired (card AX, change 181). The login screen then says "Log in
    /// again". A logout, a login that works and a reset clear it.
    public var sessionEnded = false
    /// A restore of the stored login runs. The login screen offers no Log in row meanwhile,
    /// so a browser login cannot race it. Skins show "Signing in…".
    public var restoring = false
    /// Liked Songs (once read) first, then the playlists. Each part loads when its screen opens.
    public var library: [Playlist] = [] { didSet { albumLists = AlbumListCache() } }
    /// The words of the active service's library ("Liked Songs" on Spotify), from the `Library`.
    public var words = LibraryWords.spotify { didSet { albumLists = AlbumListCache() } }
    /// CLA-250: `albums`, `coverFlowAlbums` and `outsideTracks`, kept until an input changes.
    var albumLists = AlbumListCache()
    /// CLA-308: changes each time an input of the album lists changes (`library`, `artists`,
    /// `artistsLoaded`, `words`, `songsScope`, `coverFlowShows`), so the phone knows when the
    /// Cover Flow covers may have changed. A count, not the lists: no compare needed.
    public var albumListsGeneration: Int { albumLists.generation }
    /// The list that Albums and Cover Flow group into albums, from the `Library`.
    public var albumsList: String { words.albumsList }
    /// The list Shuffle Songs plays. With the library rows (Apple Music), all library songs,
    /// the same as the Songs list, as on an iPod (change 278). Else the liked list.
    public var shuffleList: String { words.libraryRows ? Playlist.songsID : Playlist.likedSongsID }
    /// CLA-223: the list that the Songs row opens and Shuffle Songs plays: `Playlist.allSongsID`
    /// with the Songs setting All (where the service has it), else `shuffleList`.
    public var shuffleTarget: String { words.songsScopeRow && songsScope == .all ? Playlist.allSongsID : shuffleList }
    /// The liked list's name on the active service.
    public var likedSongsName: String {
        get { words.likedSongs }
        set { words.likedSongs = newValue }
    }
    /// The service that the Settings "Service" row shows after a press, until Settings closes.
    /// Leaving Settings switches to it (card BM, change 256). nil: no press since Settings opened.
    public var pendingService: MusicService?
    /// The covers that take turns on the main menu's right side. `refreshArt` sets them.
    public var mainArt: [Track] = []
    /// CLA-202: the main menu covers from the last session (`.coversRemembered`), which
    /// `refreshArt` shows until it has covers of its own. Empty after that, and after a log out.
    public var rememberedArt: [RememberedCover] = []
    /// The main menu row whose covers show. It follows the selection `artDelay` after the last
    /// change, so a fast scroll does not flicker.
    public var artRow: Row?
    /// When `artRow` takes the selected row. 0 when it already has it.
    public var artUntil: Double = 0
    /// Sets the random order of the covers. The reducer picks a new one with `env.random`
    /// each time the main menu opens.
    public var artSeed = 0
    /// CLA-303: the covers of the set before, which the set that shows leaves out while the pool
    /// has others, and the cover that may not come first (the last one of the set before, so no
    /// cover fades to itself). Empty and nil for the first set after the menu opens.
    public var artSkip: Set<String> = []
    public var artAvoid: String?
    /// CLA-315: the `artSeed` the set that shows was picked with from `artPool` (a default row).
    /// Nil when it came from another row, the playing song or the remembered covers, and when
    /// the menu opens. While it is the seed, a full set stays as the pool grows (`refreshArt`).
    public var artPicked: Int?
    /// CLA-303: when `MainArt` started the set that shows (the menu opened or the set changed).
    public var artSetAt: Double = 0
    /// CLA-303: when the set that shows gives way to `nextArt`: a moment before its first cover
    /// would come back (`artLead`). 0 when it does not change (not the main menu, a row with its
    /// own covers, not Apple Music, or `mainArtCount` covers or fewer in the pool).
    public var artLoopUntil: Double = 0
    /// CLA-303: the next set and its seed, picked when a set starts, so its covers load early.
    public var nextArt: [Track] = []
    public var nextArtSeed = 0
    /// CLA-315 (Codex on #869): the size of `artPool` that `nextArt` was picked from, or -1 when
    /// the pool may have changed while a set stays (`refreshArt`). Then `armArtLoop` picks the
    /// next set again, with the same seed, from the whole pool.
    public var nextArtPool = 0
    /// The playlist list was read in this session.
    public var playlistsLoaded = false
    /// The library's artists in `Playlist.nameOrder`, with no tracks (card BN), and whether
    /// they were read in this session.
    public var artists: [Playlist] = [] { didSet { albumLists = AlbumListCache() } }
    public var artistsLoaded = false { didSet { albumLists = AlbumListCache() } }
    /// The `readAt` and `refreshing` key of the artists. No list ID starts with ":".
    public static let artistsKey = ":artists"
    /// The playlists (and `Playlist.likedSongsID`) whose tracks were read in this session.
    public var loadedTracks: Set<String> = []
    /// CLA-272 (Codex on #784): another song, or none, drops the quality report, so a return to
    /// an earlier song does not show its old report before a new one comes.
    public var current: TrackRef? {
        didSet {
            guard current?.track != oldValue?.track else { return }
            // CLA-318: a report that came before its song shows now; any other report goes.
            audioReport = current != nil && audioReportAhead?.track == current?.track ? audioReportAhead : nil
            audioReportAhead = nil
        }
    }
    /// What `current` showed before the newest load, so a load that fails can show it again.
    public var beforeLoad: BeforeLoad?
    /// A load started and the engine did not report it yet. A new load then keeps `beforeLoad`.
    public var loadPending = false
    /// CLA-353: when the song that starts now was asked for (the reducer's clock), on the phone
    /// only (`Features.playKeepsStart`). Nil once its time moved, it failed, it paused or it
    /// stopped. Memory only: never saved.
    public var startAskedAt: Double?
    /// Library sync fix B: an Apple Music pick whose load failed. Play loads it again, with its
    /// list, in place of playing the old queue that `current` shows again. Any other play step
    /// (a new pick, Next, Prev, a seek, Pause, a song change, a stop) forgets it.
    public var failedPick: TrackRef?
    /// CLA-323: the last `.loadFailed` said its load had replaced the old queue
    /// (`LoadFailure.oldSongStopped`), so the old song shows paused and is not loaded.
    public var failStopped = false
    /// CLA-323: the song on screen came back paused after such a failure and nothing is loaded:
    /// Play retries the failed pick; Next, Prev and a seek send nothing to the player.
    public var oldSongUnloaded: Bool { failStopped && failedPick != nil && !isPlaying }
    /// Tracks that Spotify played from outside our copy of the list, read one at a time.
    /// Memory only, at most `extraTrackLimit`, the oldest goes first. Emptied at sign-out.
    public var extraTracks: [Track] = []
    /// Track IDs whose read runs or failed in this session, so each is read only once.
    public var trackReads: Set<String> = []
    /// CLA-170: the reads in `trackReads` that have not answered yet, with when each was asked.
    /// A read silent for `readWait` seconds is dropped here by `.tick` (a late answer still applies).
    public var readsPending: [String: Double] = [:]
    /// CLA-170: the words of the last current song we knew, kept when Spotify moves on to a song
    /// we do not know yet. Nil when there was none (an adopted song).
    public var heldWords: NowWords?
    /// When each list was last read, by `readKey`. Opening a list older than `staleAfter`
    /// reads it again in the background.
    public var readAt: [String: Double] = [:]
    /// The `readKey`s whose background re-read runs, so each runs once at a time.
    public var refreshing: Set<String> = []
    /// CLA-274 (Codex on #794): the `refreshing` reads that ran when the library changed. Their
    /// answer can be from before the change, so it does not count as fresh: the list reads again.
    public var staleReads: Set<String> = []
    /// Playlists whose tracks are read for the covers, with the token of each read, so each is
    /// read once and a late result from before a logout or reset is ignored.
    public var artReads: [String: Int] = [:]
    /// The token of the last cover read. Kept apart from `tok`, so cover reads do not change list tokens.
    public var artTok = 0
    public var t: Double = 0
    public var isPlaying = false
    public var volume = 60
    /// CLA-168: Spotify's volume while Apple Music is active (then `volume` is the Mac's).
    public var spotifyVolume = 60
    public var shuffle = false
    public var repeatMode = RepeatMode.off
    /// CLA-223: the Songs setting, All by default. It counts only where `words.songsScopeRow` is on.
    public var songsScope = SongsScope.all { didSet { albumLists = AlbumListCache() } }
    public var skin = Skin.pocket
    /// The classic's color: Black by default (Jason 15:33 JST 11-22). `Settings` keeps Silver
    /// for a Mac set up before. Only Black or Silver (`DeviceBody.classic.colors`).
    public var deviceColor = DeviceColor.black
    /// CLA-196: the test flag `body.on` (UserDefaults, read only). Off: the classic only.
    public var bodyOn = false
    /// CLA-196: the Body setting, and the color while the body is the Nano. They count only
    /// with `bodyOn`. The device has one color (Jason 01:22 JST 12-04): with the flag on,
    /// on the Nano `deviceColor` is `nanoColor.onClassic`, and on the Classic both are the same.
    /// Change the body with `setBody(_:)`, so the color rule holds.
    public var body = DeviceBody.classic
    public var nanoColor = DeviceColor.black  // CLA-196 (Jason 01:29 JST 12-04): the Nano starts Black
    /// CLA-196 color rule (Jason 01:22-01:23 JST 12-04): a Body change keeps the device's one
    /// color. A Nano-only color (Pink, Blue, Green, Red) turns the Classic Black, and the old color
    /// is not remembered: back on the Nano it is Black.
    public mutating func setBody(_ new: DeviceBody) {
        guard new != body else { return }
        if body == .nano { deviceColor = nanoColor.onClassic }
        nanoColor = deviceColor
        body = new
    }
    /// The body that shows: the setting with `bodyOn`, else the classic.
    public var shownBody: DeviceBody {
        guard bodyOn else { return .classic }
        // On Pick Your myPod the selected row's body shows, so a turn tries it on at once.
        guard top.screen == .pickBody, DeviceBody.allCases.indices.contains(top.sel) else { return body }
        return DeviceBody.allCases[top.sel]
    }
    /// The shown body's color setting; a color that is not the body's gives its first. With the
    /// flag on, a set color is the device's one color, so both bodies' values follow it.
    public var color: DeviceColor {
        get {
            // The one color comes from the saved body; on Pick Your myPod the other body tries it on.
            let one = bodyOn && body == .nano ? nanoColor : deviceColor
            let c = shownBody == .nano ? one : one.onClassic
            return shownBody.colors.contains(c) ? c : shownBody.colors[0]
        }
        set {
            guard shownBody.colors.contains(newValue) else { return }
            if shownBody == .nano {
                (nanoColor, deviceColor) = (newValue, newValue.onClassic)
            } else {
                deviceColor = newValue
                if bodyOn { nanoColor = newValue }  // flag off: as before, the nano's value stays
            }
        }
    }
    /// The color the device shows: on the color pick (card AW), the selected row's color, so a
    /// turn tries it on at once; else the setting.
    public var shownColor: DeviceColor {
        let colors = shownBody.colors
        guard top.screen == .color, colors.indices.contains(top.sel) else { return color }
        return colors[top.sel]
    }
    public var clicker = true
    /// CLA-224: the lock screen card while music plays (iPhone only, `Features.lockScreen`). Off by
    /// default since CLA-357 (Jason 12:01 JST 12-17); a saved value stays.
    public var lockScreen = false
    /// CLA-272: the Audio Quality setting: Now Playing shows the quality mark (iPhone only,
    /// `Features.audioBadge`). Show by default.
    public var audioQuality = true
    /// CLA-227: the Screen setting (iPhone only, `Features.screenGlassChoice`). The phone loads
    /// White when no choice is saved (`AppState.settings`); the Mac stays Blue.
    public var screenGlass = ScreenGlass.blue
    /// CLA-226: the Keep Screen On setting (iPhone only, `Features.keepScreenOn`). Off by default.
    public var keepScreenOn = false
    /// CLA-226: when playback last stopped (nil while a song plays). Two minutes after it, the
    /// phone may lock again (`keepAwake(at:)`). Memory only.
    public var playStoppedAt: Double?
    /// CLA-226: the myPod screen is dark (`darkDue`). Memory only.
    public var backlightDark = false
    /// CLA-360: the drawn screen's brightness on the iPhone, 0 to 100 in steps of 5 (the wheel on
    /// `Screen.brightness`). 100 (the default) is today's look. Never below 100 on the Mac.
    public var brightness = 100
    /// The iPhone's Wheel setting (`Features.wheelColor`). Black (the default) is today's wheel;
    /// always Black on the Mac.
    public var wheelColor = WheelColor.black
    /// The iPhone's Haptics setting (`Features.haptics`). Light (the default) is today's taps;
    /// always Light on the Mac, which keeps its Clicker for the sound and the tap.
    public var haptics = HapticsLevel.light
    /// CLA-360: the factor the skin draws the whole screen at (`brightness` 0 = 0.40, 100 = 1).
    public var screenDim: Double { 0.40 + 0.60 * Double(clamp(brightness, 0, 100)) / 100 }
    /// CLA-226: the last touch (an input, a wake, the app's return or start), for the dark clock.
    /// Not `lastInputAt`, which the idle jump to Now Playing starts again.
    public var lastTouchAt = 0.0
    /// CLA-226: the app is in front (`.appInactive`, `.appActive`).
    public var appFront = true
    /// CLA-272: the engine's last quality report (`AppState.audioBadge`). Memory only.
    public var audioReport: AudioBadgeReport?
    /// CLA-318: a report for a song that is not current yet (the engine reports each quality
    /// once, and it can come before the song change). It shows if that song is the next current
    /// one. Memory only.
    public var audioReportAhead: AudioBadgeReport?
    /// CLA-220: the Cover Flow setting. It counts only where `words.coverFlowPlaylists` is on.
    public var coverFlowShows = CoverFlowShows.all { didSet { albumLists = AlbumListCache() } }
    /// CLA-259: the Artists setting, My songs by default. It counts only with `artistsOpenPopular`.
    public var artistShows = ArtistShows.mySongs
    /// CLA-259: the account can play catalog songs. False after a login with no subscription
    /// (the iPhone, CLA-253): then the Artists row hides and artists open as My songs, while the
    /// saved setting stays. Memory only; each login sets it again.
    public var catalogPlays = true
    /// Card AN.1 (CLA-43): the menu bar icon shows. On by default, as in `Settings`.
    public var menuBar = true
    /// The music service that plays and that the lists come from (CLA-103). Spotify by default.
    public var service = MusicService.spotify
    /// CLA-183: the `search.on` test switch: the main menu has a Search row.
    public var searchOn = false
    /// CLA-183, card CS: what Search shows, on the heap (`SearchState`), so AppState grows by
    /// one pointer only. Each byte of AppState costs about 140 bytes of the reducer's debug stack
    /// frame, which is near the 512 KB of a macOS test thread.
    var searchBox = Heap(SearchState())
    /// CLA-202: the launch read-ahead (`Features.readAhead`, `readAheads`), on the heap as Search's.
    var readAheadBox = Heap(ReadAheadState())
    /// CLA-331: the last run's song coming back (`ResumeState`), on the heap as Search's.
    var resumeBox = Heap(ResumeState())
    /// CLA-367 PR 3: the cover IDs remembered from the last launches (`RememberedCoverIDs`), on
    /// the heap as Search's.
    var coverIDsBox = Heap(RememberedCoverIDs())
    /// Saved library lists (Jason 15:34 JST 12-19): the lists shown from the file until a read
    /// answers them (`SavedListsState`), on the heap as Search's.
    var savedListsBox = Heap(SavedListsState())
    /// What is typed on Search. `searchResults` follows it and the library (the reducer computes
    /// it in one place). `searchPicked`: a row is selected; until the wheel or Return, none is,
    /// and `Frame.sel` stays 0.
    public var searchQuery: String {
        get { searchBox.value.query }
        set { searchBox.value.query = newValue }
    }
    public var searchResults: [Search.Result] {
        get { searchBox.value.results }
        set { searchBox.value.results = newValue }
    }
    public var searchPicked: Bool {
        get { searchBox.value.picked }
        set { searchBox.value.picked = newValue }
    }
    /// CLA-183: the library's names for Search, made when it opens and when library data
    /// arrives while it is open (`Search.Index`), so each key is fast. nil while it is closed.
    public var searchIndex: Search.Index? {
        get { searchBox.value.index }
        set { searchBox.value.index = newValue }
    }
    /// Card CR: On This Mac read the whole library, and it has no song that can play: no song,
    /// or only songs whose files are missing (`localOnDrive`).
    public var localEmpty: Bool {
        service == .local && loadedTracks.contains(Playlist.libraryID)
            && tracks(in: Playlist.libraryID).allSatisfy(\.missing)
    }
    /// Card CR: the library has songs, but no file of them is on this Mac now. Most often the
    /// library is on a drive that is not connected: "Your music is on a drive".
    public var localOnDrive: Bool { localEmpty && !tracks(in: Playlist.libraryID).isEmpty }
    /// When About opened (card BF). Its scroll bar shows from 0.3 s after (change 207).
    public var aboutAt: Double = 0
    /// #1360: whether the person got the app before `Founder.cutoff` (`.appFirstGot`), or nil
    /// while not known. In memory only.
    public var founderNow: Bool?
    /// #1360: `founderNow` as it was when About opened: About decides once, so no row moves
    /// when the answer comes while it shows.
    public var aboutFounder = false
    /// About is one page that scrolls 3 wheel steps (card BS, changes 294 and 295; card BF.2).
    /// Its step is the frame's `off`. Each stop ends on a whole row. At step 1 the Status row is
    /// selected when it opens; from step 2 Licenses is selected, and a press opens Licenses.
    /// Card CC (change 370): the Version row shows at step 0, so there is one step less.
    public static let aboutSteps = 3, aboutStatusStep = 1, aboutLicensesStep = 2
    /// The last step of About here: `aboutSteps` on the Mac; one less on the iPhone, which has no
    /// Third-Party Licenses row (`Features.licenses`), so its end follows the Status row.
    public var aboutLastStep: Int { features.licenses ? Self.aboutSteps : Self.aboutSteps - 1 }

    /// CLA-141, card BF.2: About's Status row. In memory only: the app saves no email.
    public var aboutStatus: AboutStatus {
        guard activated else { return .notActivated }
        if case .active(let info) = activation { return .activated(info) }
        return .activated(nil)
    }
    /// The row at `aboutStatusStep` opens something: Activation, or on the phone a new mail (card CX).
    public var aboutStatusOpens: Bool { features.mailReport || aboutStatus.opens }
    /// When the capybara's last wave started: 0.35 s after About opens, and on a press or a
    /// wake (change 210). The tagline's glint starts with it (change 209).
    public var aboutWaveAt: Double = 0
    /// When the person's last input came (`Action.isUserInput`), for the iPhone's idle jump to
    /// Now Playing (`idleNowDue`).
    public var lastInputAt: Double = 0
    /// The last About input that restarted the idle clock, and the pose at that moment.
    public var aboutIdleAt: Double = 0
    public var aboutIdleHold = AboutPoseNow(pose: .stand, since: 0, from: .stand, cut: true)
    /// nil when the Mac has no battery, or before the app reads it.
    public var battery: Battery?
    public var nowMode = NowMode.volume
    /// When the volume bar hides, or when a scrub, shuffle or repeat slider goes back to the
    /// progress bar. 0 when nothing is timed.
    public var overlayUntil: Double = 0
    /// When a list's scroll bar fades out: `scrollBarTime` after the last wheel step on a
    /// list or the last screen change. 0 when the bar is hidden.
    public var scrollUntil: Double = 0
    /// Counts screen changes, so a skin can slide the new screen in. `navForward` is true when
    /// a screen opened, false on a way back.
    public var navSeq = 0
    public var navForward = true
    /// Counts the moves between a half screen (`isHalf`) and a full one, and to and from Hello.
    /// On those, a skin pushes the whole screen, with its title bar; on other moves only the
    /// content slides.
    public var wholeSeq = 0
    /// CLA-375 part 2: `navSeq` when `wholeSeq` last changed: the move the whole screen came in
    /// with. A screen still coming in when the next move starts keeps that move's place.
    public var wholeCame = 0
    /// How the last screen change moves, so a skin can draw it (Round 9, cards AE, AF, AH).
    public var navMove = NavMove.push
    /// Quick wheel steps on a list move more rows.
    public var wheelSpeed = WheelSpeed()
    /// The album that Cover Flow showed last, so it opens there again when nothing plays.
    public var coverFlowAlbum: String?
    /// CLA-257: the cover tap that waits for its `.nowCoverFly`, and the counter of its tokens.
    var coverTap: CoverTap?
    var tapTok = 0
    /// CLA-257: the song that the panel of a cover tap selects when its read comes in.
    var panelSong: PanelSong?
    /// CLA-306: the finger on the iPhone's Cover Flow strip, on the heap as Search's: a coast is
    /// about 70 bytes, and each byte of AppState adds to the reducer's debug stack frame (macOS
    /// test threads crashed with signal 10 when these were inline).
    var flowBox = Heap(FlowState())
    /// CLA-365: the phone's offline state (`PhoneOffline`), on the heap as `flowBox`. The lists
    /// are made again when the filter they show changes.
    /// The iPhone first run's flow (`FirstRunFlow`). Not saved.
    var firstRunBox = Heap(FirstRunFlow())
    var offlineBox = Heap(PhoneOffline()) {
        didSet { if oldValue.value.filter != offlineBox.value.filter { albumLists = AlbumListCache() } }
    }
    /// CLA-306: a finger's drag or a flick's coast on the iPhone's Cover Flow strip.
    public var flowGesture: FlowGesture? {
        get { flowBox.value.gesture }
        set { flowBox.value.gesture = newValue }
    }
    var flowTok: Int {
        get { flowBox.value.token }
        set { flowBox.value.token = newValue }
    }
    /// CLA-306: the finger that is down came down on a coast and stopped it: its tap does nothing more.
    var flowCaught: Bool {
        get { flowBox.value.caught }
        set { flowBox.value.caught = newValue }
    }
    /// CLA-369: the direction of the last Cover Flow wheel step, for `FastSpin.oneWay`. In the
    /// heap box, so `AppState` does not grow.
    var coverFlowStepSign: Int {
        get { flowBox.value.stepSign }
        set { flowBox.value.stepSign = newValue }
    }
    /// The times of the last Cover Flow wheel steps, at most `features.fastSpin.steps`.
    public var coverFlowSteps: [Double] = []
    /// While Cover Flow shows the big letter: each wheel step jumps to the next or previous
    /// letter. 0 when the letter is hidden.
    public var letterUntil: Double = 0
    public var toast = ""
    public var toastUntil: Double = 0
    /// The first-time hint that shows now (Round 14 card BA): its wheel label glows from
    /// `hintAt`, and after `hintTipAfter` its tip shows (`hintTip`). nil when none shows.
    /// Only one shows at a time.
    public var hint: Hint?
    public var hintAt: Double = 0
    public var hintTip = false
    /// The hints that ended for good: their action was done, or their tip showed in full.
    /// Saved with the settings.
    public var hintsDone: Set<Hint> = []
    /// A status toast that came while a hint showed. It shows when the hint ends.
    public var heldToast = ""
    /// The tip comes after 3 glow pulses of 2.4 s (change 195), and stays for at most 10 s.
    public static let hintTipAfter = 7.2, hintTipTime = 10.0
    /// The play/pause and next hints wait until a song has played this many seconds on Now
    /// Playing (changes 176 and 177).
    public static let hintPlayTime = 10.0
    /// `navSeq` when the play/pause hint ended. The next hint waits for a later visit to Now
    /// Playing (change 177). -1 before.
    public var hintPlaySeq = -1
    /// When `.tick` next moves the hint on: its tip shows, or it ends. 0 when nothing is due: no
    /// hint, or a tour tip that shows (it waits for its press). Like every deadline that `.tick`
    /// ends, the app's ticker must check it, or `.tick` never comes.
    public var hintDue: Double {
        guard let hint else { return tourPlace && toast.isEmpty ? tourShowAt : 0 }  // a tour hint waits to show
        if hint.isTour { return hintTip ? 0 : hintAt + Self.tourTipAfter }
        return hintAt + Self.hintTipAfter + (hintTip ? Self.hintTipTime : 0)
    }
    /// When the tip of the hint that shows starts to fade in.
    public var hintTipAt: Double {
        guard let hint, hint.isTour else { return hintAt + Self.hintTipAfter }
        return glowsFirst(hint) ? hintAt + Self.tourTipAfter : hintAt
    }
    /// The tour hint glows first and its words come `tourTipAfter` later: Play, and the menu
    /// bar hint with its device label (card CE look A, the default since Jason's OK at 16:23
    /// JST 11-21).
    public func glowsFirst(_ hint: Hint?) -> Bool {
        hint == .tourPlay || hint == .tourMenuBar
    }
    /// The hint that shows has a look on the device: a wheel label glow or words. The menu bar
    /// hint glows in the menu bar, and its words show on the device (card CE look A).
    public var hintOnDevice: Bool {
        guard let hint else { return false }
        return hint.onDevice || hint == .tourMenuBar
    }
    /// The first-run hints (card BA.2, change 238): a queue of Play, Next and MENU. It starts
    /// at "You’re all set" after the first setup and runs until all three are done. Saved.
    public var tourOn = false
    /// How many times other input hid each tour hint while its words showed. At
    /// `tourHideMax` that hint is done. Saved.
    public var tourHides: [Hint: Int] = [:]
    /// The last input. A tour hint shows after `tourRest` with no input, on its screen.
    public var tourRestAt: Double = 0
    /// The tour step that runs, also while it waits to show: the first one not done. `hint` is
    /// that step while it shows. nil when no tour runs.
    public var tour: Hint? {
        tourOn ? tourSteps.first(where: { !hintsDone.contains($0) }) : nil
    }
    /// The tour's steps in order. CLA-163, card CE.1: with the hints trial on, the turn hint
    /// comes after MENU, and the menu bar hint comes last, only while the Menu Bar setting is
    /// on (389). Jason 00:32 JST 11-21: the turn hint first, then the menu bar hint.
    public var tourSteps: [Hint] {
        guard hintsTrial else { return [.tourPlay, .tourNext, .tourMenu] }
        let f = features  // CLA-202: no turn and no menu bar step on the phone
        return [.tourPlay, .tourNext, .tourMenu] + (f.views3D ? [.tourTurn] : []) + (menuBar && f.menuBar ? [.tourMenuBar] : [])
    }
    /// The tour step is on its screen: Play on the main menu, Next and MENU on Now Playing
    /// with the time bar row. A scrub, shuffle or repeat bar needs that row, as for the BA hints.
    public var tourPlace: Bool {
        // Not while a ⌘ turn holds the device (Codex on #375): the next hint waits for the landing.
        // Not on the Duo inner album screen (Designer 2, 12-23): no hints or tour tips there.
        guard let tour, setupDone, signedIn, stack.first?.screen == .main, !deviceTurned, !innerShows else { return false }
        if tour == .tourMenuBar { return true }  // the icon glows over any screen
        if tour == .tourTurn { return top.screen != .about }  // under the device; About turns it its own way
        return tour == .tourPlay ? top.screen == .main : top.screen == .now && current != nil && nowMode == .volume
    }
    /// When the waiting tour hint shows. Play glows first and its words come `tourTipAfter`
    /// later, so they show after `tourRest` like the words of Next and MENU. Next and MENU
    /// also wait for the volume bar to hide. The menu bar hint's device label (card CE look A)
    /// waits for a Shuffle or Repeat slider to hide (Codex on #377).
    public var tourShowAt: Double {
        if tour == .tourMenuBar {
            return max(tourRestAt + Self.tourRest, overlayUntil) - Self.tourTipAfter
        }
        return glowsFirst(tour) ? tourRestAt + Self.tourRest - Self.tourTipAfter : max(tourRestAt + Self.tourRest, overlayUntil)
    }
    public static let tourTipAfter = 2.4, tourRest = 3.0, tourHideMax = 3
    public var offline = false
    /// CLA-202: the device (`Platform`). Not in `settings`; `.reset` keeps it.
    public internal(set) var platform = Platform.mac
    /// #809: the store has a `LibraryWriter` (only the iPhone gives one). The store sets it;
    /// `.reset` keeps it.
    public internal(set) var hasLibraryWriter = false
    /// iPhone Duo outer display: the shape of the app's window (`.screenShape`). Short: two-line
    /// lists show 5 rows (`Features.twoLineRows`). Not saved; a reset keeps it.
    public internal(set) var phoneScreen = PhoneScreen.tall
    /// #1170: the Duo inner display's album screen, kept on the heap (CLA-350: the state's size).
    var innerBox = Heap(InnerAlbums())
    public internal(set) var inner: InnerAlbums {
        get { innerBox.value }
        set { innerBox.value = newValue }
    }
    /// CLA-320: the songs whose add runs now, each with true once its "Added to Library" showed
    /// (`.libraryAddStarted`). A second hold of such a song starts no second add.
    public var addsRunning: [String: Bool] = [:]

    public init() {}

    public var top: Frame {
        get { stack[stack.count - 1] }
        set { stack[stack.count - 1] = newValue }
    }

    /// CLA-140: this Mac is not activated. CLA-156: the gate is always on, in every beta build.
    /// Paid flow: a launch build asks for no email; it counts free songs instead (`payGated`).
    var activateGated: Bool { !activated && features.activation && !launchBuild }  // CLA-202: never on the phone

    /// Paid flow (Jason 12-06): a signed build with `MyPodLaunch`. A beta build stays as it was.
    public var launchBuild: Bool { beta?.launch == true }
    /// Paid flow: this launch build counts played songs. Paid Macs and seat Macs (`activated`)
    /// never count.
    /// The Mac App Store version: the pay screen's Restore line is its row 1 ("Join myPod" is row 0).
    public static let payRestoreRow = 1
    var freeCounts: Bool { !activated && (launchBuild && features.activation || features.storePurchase) }
    /// Paid flow: the free songs are used up, so the pay screen shows at the next song and at launch.
    var payGated: Bool { freeCounts && (freeSongs.count >= freeSongLimit || freeSeconds >= freeTimeLimit) }
    /// Paid flow: the free time is used up (`freeTimeLimit`).
    var freeTimeUp: Bool { freeCounts && freeSeconds >= freeTimeLimit }
    /// Paid flow: the free time counts now: not joined, after setup, the window shows.
    var freeTimeCounts: Bool { freeCounts && setupDone && freeWindowShown }
    /// Paid flow: the free time passes its limit at `now` (a tick adds it and locks).
    func freeTimeDue(at now: Double) -> Bool {
        guard let at = freeShownAt, freeCounts, freeSeconds < freeTimeLimit else { return false }
        return freeSeconds + min(now - at, windowGapLimit) >= freeTimeLimit
    }
    /// Paid flow (Jason 23:50 JST 12-07): locked, but the pay screen does not show, on the main
    /// screens (a launch, the time limit). A counted free song still playing ends first, as before;
    /// the time limit stops it at once.
    var payLockDue: Bool {
        payGated && setupDone && signedIn && stack.first?.screen == .main && !stack.contains(where: { $0.screen == .pay }) && (freeTimeUp || !isPlaying)
    }

    /// The warning (change 233) may open now: on the main screens, signed in, after setup. It
    /// waits while a list loads, because a load ends only on its own frame.
    var canWarnBeta: Bool {
        signedIn && stack.first?.screen == .main && !top.loading && top.screen != .spotifyApp
            && top.screen != .betaSoon && top.screen != .betaNew
    }

    /// The beta that warns on day 27 and ends on day 30, and shows the BETA pill and "Beta" in
    /// About: a signed beta build. Nil for a launch build (`BetaBuild.launch`) and an ad-hoc build.
    public var timedBeta: BetaBuild? { beta.flatMap { $0.launch ? nil : $0 } }

    /// The build that checks for a newer build and shows card BV's notice: a beta, and a launch
    /// build with its own feed and words (Jason OK 17:27 JST 12-07, "Update" / "A new version is
    /// out"). An ad-hoc build has none.
    var newBuildNotices: BetaBuild? { beta }

    /// Card BV (changes 312 to 314): the notice of a newer beta waits to show. Only a beta
    /// checks; the build must be newer than this one and than the last notice, and neither the
    /// day-27 warning nor the notice has shown on this launch. It never comes in after a key or
    /// a wheel turn ("never interrupt"): the build stays saved for the next launch.
    var newBetaWaits: Bool {
        guard let beta = newBuildNotices, let latest = newBetaNow, latest > beta.number, latest > (betaNoticed ?? 0) else { return false }
        return !touched && !betaWarnedNow && !betaNoticedNow
    }

    /// When `.tick` must next look at the beta: the warning, or the end. 0 when nothing is due
    /// (a launch build: no warning and no end).
    /// Like every deadline that `.tick` ends, the app's ticker must check it.
    public var betaDue: Double {
        if newBetaWaits && canWarnBeta && top.screen != .betaEnded { return 1 }  // card BV: due now
        guard let beta = timedBeta, top.screen != .betaEnded else { return 0 }
        return betaWarned != beta.signed && canWarnBeta ? beta.warnsAt : beta.endsAt
    }

    /// The Cover Flow frame, while Cover Flow or its song panel shows. Its `sel` is the album
    /// in the middle, also while the panel shows the album's songs.
    public var coverFlowFrame: Frame? {
        switch top.screen {
        case .coverFlow, .albumPanel: stack.last { $0.screen == .coverFlow }
        default: nil
        }
    }

    /// The song panel's cover can fly to Now Playing and back (card AH): only while Clasify is online.
    public var canFly: Bool { !offline }

    /// Now Playing over Cover Flow's covers, playing the middle album: Play there flew its cover
    /// to Now Playing (CLA-173, card CI 397 A). Not offline: a plain slide.
    public var nowOverCovers: Bool {
        guard canFly, top.screen == .now, stack.count >= 2, stack[stack.count - 2].screen == .coverFlow else { return false }
        let sel = stack[stack.count - 2].sel
        let albums = coverFlowAlbums
        return albums.indices.contains(sel) && current?.playlist == albums[sel].id
    }

    /// Now Playing over Cover Flow's song panel, reached by the cover's flight (card AH). Only
    /// while the panel's album plays: after a failed load brings back another track, Now
    /// Playing shows that track's cover, so no panel cover may fly back. CLA-257: or while the
    /// playing song is from the panel's album, as after a cover tap: Now Playing shows that
    /// album's cover.
    public var nowOverPanel: Bool {
        guard canFly, top.screen == .now, stack.count >= 2, case .albumPanel(let album) = stack[stack.count - 2].screen,
            let current
        else {
            return false
        }
        return current.playlist == album || track(current).flatMap(coverFlowAlbumID) == album
    }

    /// CLA-257: the album that a tap on Now Playing's cover opens, and its place in Cover Flow:
    /// the playing song's album, when Cover Flow shows it and the service has the tap
    /// (`LibraryWords.coverOpensAlbum`). Nil: the cover takes no tap, so it does not click.
    public var coverTapAlbum: (id: String, index: Int)? {
        guard words.coverOpensAlbum, top.screen == .now, stack.first?.screen == .main,
            let current, let song = track(current), let album = coverFlowAlbumID(of: song),
            let index = coverFlowIndex[album]
        else { return nil }
        return (album, index)
    }

    /// CLA-257: the tap whose fly back waits: the skin sends `.nowCoverFly` with it once Cover
    /// Flow's view is under Now Playing.
    public var coverTapToken: Int? { coverTap?.token }

    /// `coverFlowAlbums`' places by album ID.
    var coverFlowIndex: [String: Int] {
        albumLists.coverFlowIndex {
            Dictionary(coverFlowAlbums.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        }
    }

    /// CLA-257: the Cover Flow album of a song: its own album when Cover Flow shows it, else the
    /// library album that it joins by CLA-250's rule. A song from a playlist or Favorite Songs
    /// has an album ID made from its album's name and artist, not the library album's ID.
    func coverFlowAlbumID(of song: Track) -> String? {
        guard let album = song.album else { return nil }
        if coverFlowIndex[album.id] != nil { return album.id }
        // CLA-340: a library song of a library album shown as its outside album.
        if let joined = libraryJoins[album.id]?.outside, coverFlowIndex[joined] != nil { return joined }
        // Codex on #917: an outside ID that moved (artist line to picture, CLA-333) or whose
        // playlist songs left (shown as its library album) finds the entry Cover Flow shows.
        // Kept per ID: Now Playing reads this at each render (`coverTapAlbum`, `nowOverPanel`).
        let moved = albumLists.movedEntry(album.id) {
            coverFlowIndex(of: album.id, in: coverFlowAlbums).map { coverFlowAlbums[$0].id }
        }
        if let moved { return moved }
        guard let joined = nameArtistJoins[Album.joinKey(album.name, song.artist)], coverFlowIndex[joined] != nil else { return nil }
        return joined
    }

    /// CLA-257: the library albums (`albumsList`) by their join key (CLA-250): the album's name
    /// with each of its songs' artists, and with its album artist.
    var nameArtistJoins: [String: String] {
        albumLists.albumJoins {
            var joins: [String: String] = [:]
            for track in tracks(in: albumsList) {
                guard let album = track.album else { continue }
                joins[Album.joinKey(album.name, track.artist)] = joins[Album.joinKey(album.name, track.artist)] ?? album.id
                if let artist = album.artist { joins[Album.joinKey(album.name, artist)] = joins[Album.joinKey(album.name, artist)] ?? album.id }
            }
            return joins
        }
    }

    /// #1340 (log only): why Now Playing's cover takes no tap (`coverTapAlbum` is nil), with the
    /// steps of `coverFlowAlbumID(of:)` that missed. Nil when it takes the tap, or when Now
    /// Playing shows no song.
    public var coverTapMiss: CoverTapMiss? {
        guard top.screen == .now, let current, let song = track(current), coverTapAlbum == nil else { return nil }
        guard words.coverOpensAlbum else { return .serviceHasNoTap }
        guard stack.first?.screen == .main else { return .notFromMain }
        guard let album = song.album else { return .noAlbum }
        let shown = { (id: String?) -> CoverTapMiss.Step in id.map { coverFlowIndex[$0] != nil ? .shown : .notShown } ?? .none }
        let joins = nameArtistJoins
        let picture: CoverTapMiss.Step = OutsideAlbum.hasPicture(album.id)
            ? shown(LibraryJoin.libraryAlbum(forOutside: album.id, in: allTracks(in: albumsList))) : .noKey
        return .notShown(CoverTapMiss.Steps(
            library: shown(libraryJoins[album.id]?.outside),
            moved: shown(coverFlowIndex(of: album.id, in: coverFlowAlbums).map { coverFlowAlbums[$0].id }),
            nameArtist: shown(joins[Album.joinKey(album.name, song.artist)]),
            albumArtist: album.artist.map { shown(joins[Album.joinKey(album.name, $0)]) } ?? .noKey,
            titlePicture: picture))
    }

    /// CLA-257: the song's row in an album's song panel: by its ID, else by its title and artist
    /// (a playlist's copy of a song can have another ID than the album's).
    func panelRow(of song: Track, in album: String) -> Int? {
        let songs = tracks(in: album)
        return songs.firstIndex { $0.id == song.id } ?? songs.firstIndex { $0.title == song.title && $0.artist == song.artist }
    }

    /// The list rows that show at once: `visibleRows`, or `Features.twoLineRows` for the taller
    /// two-line song and album rows (`trackRows` for Activation's).
    public var shownRows: Int {
        switch top.screen {
        case .tracks, .albums: return features.twoLineRows  // two-line rows: 5 on the Mac, 6 on the iPhone
        case .activation: return trackRows  // card BF.2: Activation's row
        case .search: return searchRows  // card CS
        case .albumPanel: return panelRows
        default: return visibleRows
        }
    }

    /// The selected row of the main menu, or nil on another screen.
    public var mainRow: Row? {
        guard top.screen == .main else { return nil }
        let rows = rows(for: top)
        return rows.indices.contains(top.sel) ? rows[top.sel] : nil
    }

    /// The screen is a half screen: a list pane on the left half with the covers on its right: the
    /// main menu, Playlists, Artists (CLA-222) and Albums.
    public func isHalf(_ screen: Screen) -> Bool {
        screen == .main || screen == .playlists || screen == .artists || screen == .albums
    }

    /// The selected row of a half screen, whose covers show. Nil on other screens, and while
    /// the list has no rows.
    public var halfRow: Row? {
        guard isHalf(top.screen) else { return nil }
        let rows = rows(for: top)
        return rows.indices.contains(top.sel) ? rows[top.sel] : nil
    }

    /// Picks the covers of the main menu's right side for `artRow`, into `mainArt`:
    /// - Now Playing: the playing track's cover only.
    /// - Playlists: albums from the playlists already read, or `albumsList` until one is read.
    /// - Liked Songs, Shuffle Songs and Settings: `artPool`, the covers that Cover Flow shows
    ///   (CLA-303): albums from `albumsList` (Liked Songs on Spotify, the library on Apple
    ///   Music), which setup reads, and on Apple Music its outside albums and playlists too.
    /// - A playlist on the Playlists screen, or an artist on the Artists screen (CLA-222): albums
    ///   from its songs. Until they are read, or when the read failed or has no covers, the covers
    ///   that show stay.
    /// - An album on the Albums screen: that album's cover.
    /// Up to `mainArtCount` albums, each cover once, in a random order that `artSeed` sets.
    /// With none of these, the playing track's cover. Tracks with no cover are left out.
    public mutating func refreshArt() {
        let playing = current.flatMap { track($0) }.flatMap { $0.coverID == nil ? nil : $0 }
        let liked = tracks(in: albumsList)
        let offline = features.offlineMode ? offlineBox.value.filter : nil  // CLA-365
        var pool: [Track]
        switch artRow {
        case .playlist(let id)?, .artist(let id)?, .album(let id)?:
            let known = Album.isID(id) || isLoaded(.tracks(playlist: id))  // an album has its liked songs before a read
            let picks = Self.albums(known ? tracks(in: id) : [], seed: artSeed, count: mainArtCount)
            if !picks.isEmpty { mainArt = picks; artPicked = nil }
            return
        case .nowPlaying?:
            pool = []
        case .playlists?:
            pool = library.filter { !Playlist.isHidden($0.id) && loadedTracks.contains($0.id) }
                .flatMap(\.tracks).filter { offline?.has($0) ?? true }  // CLA-365: offline, downloaded songs only
            if !pool.contains(where: { $0.coverID != nil }) { pool = liked }
        default:
            pool = artPool  // CLA-303: Cover Flow's albums and playlists
            // CLA-315 (Jason 01:11 JST 12-15: the cover changed several times on the first load):
            // the pool grows with each library read, and a bigger pool gave another set each time.
            // A full set that shows stays while all its covers are still in the pool; the new ones
            // join at the next set (`renewArt`).
            if artPicked == artSeed, mainArt.count == mainArtCount,
               Set(mainArt.compactMap(\.coverID)).isSubset(of: Set(pool.compactMap(\.coverID))) {
                nextArtPool = -1  // the pool may have changed: `armArtLoop` picks the next set again (Codex on #869)
                return
            }
        }
        // CLA-303: after a loop, the set that `renewArt` took (the same seed, skip and avoid).
        let skip = artRow.map(Self.renews) ?? true ? artSkip : []
        var picks = Self.artSet(pool, skip: skip, avoid: artAvoid, seed: artSeed, count: mainArtCount)
        let fromPool = !picks.isEmpty && !(artRow.map { $0 == .nowPlaying || $0 == .playlists } ?? false)
        if picks.isEmpty, let playing { picks = [playing] }
        mainArt = takeOverRemembered(picks)
        artPicked = fromPool ? artSeed : nil
    }

    /// CLA-303 (Jason "ok" 14:26 JST 12-14): the covers of the main menu's default rows: those
    /// of Cover Flow. One track for each album of `albumTracks` (the library's albums, and with
    /// `albumsHaveAll` the outside albums, CLA-250), then a cover-only track for each playlist
    /// that Cover Flow shows (`coverFlowPlaylists`, CLA-220) with its Cover Flow cover (CLA-254).
    /// A cover that two of them share is in once. On Spotify the same covers as `albumsList`'s.
    /// Kept in `albumLists` until an input changes, as `albums` is: `refreshArt` runs often.
    var artPool: [Track] { albumLists.artPool { makeArtPool() } }
    private func makeArtPool() -> [Track] {
        makeArtPool(offline: features.offlineMode ? offlineBox.value.filter : nil, playlists: coverFlowPlaylists)  // CLA-365 (Codex on #1000)
    }
    /// The pool with these downloaded songs only (nil: all) and these playlists. `downloadedArt`
    /// asks it with the downloaded set while online too.
    func makeArtPool(offline: DownloadedSet?, playlists: [Playlist]) -> [Track] {
        var seen: Set<String> = []
        var albums: Set<String> = []
        var pool: [Track] = []
        for track in albumTracks where offline?.has(track) ?? true {
            // An album's cover is its first song's with one, as in Cover Flow (`albumCoverIDs`).
            guard let id = track.coverID else { continue }
            if let album = track.album?.id, !albums.insert(album).inserted { continue }
            guard seen.insert(id).inserted else { continue }
            pool.append(track)
        }
        for playlist in playlists {
            guard let cover = Self.coverFlowCover(playlist), seen.insert(cover.small).inserted else { continue }
            pool.append(Track(id: playlist.id, title: playlist.name, artist: "", duration: 0, coverID: cover.small, largeCoverID: cover.large))
        }
        return pool
    }

    /// CLA-303: a main menu row whose covers come from `artPool`, so they change set after each
    /// loop. Now Playing, Playlists and the rows with their own covers keep theirs.
    static func renews(_ row: Row) -> Bool {
        switch row {
        case .playlist, .artist, .album, .nowPlaying, .playlists: false
        default: true
        }
    }

    /// CLA-303: the main menu's covers change set: Apple Music, the main menu on top with a
    /// default row (`renews`), and more covers in the pool than a set holds.
    var artRenews: Bool {
        service == .appleMusic && top.screen == .main && (artRow.map(Self.renews) ?? true)
            && artPool.count > mainArtCount
    }

    /// CLA-303: how long before the first cover of a set comes back the next set starts: the
    /// fade, and a margin for the app's 250 ms ticker, so the next set fades in over the last
    /// cover as a normal turn does.
    static let artLead = mainArtFade + 0.3

    /// CLA-303: `count` covers of `pool` in `seed`'s order, those not in `skip` first, then
    /// those in it, never `avoid` first. With an empty `skip`, `albums`.
    static func artSet(_ pool: [Track], skip: Set<String>, avoid: String?, seed: Int, count: Int) -> [Track] {
        guard !skip.isEmpty else { return albums(pool, seed: seed, count: count) }
        let fresh = albums(pool.filter { !skip.contains($0.coverID ?? "") }, seed: seed, count: count)
        let old = albums(pool.filter { skip.contains($0.coverID ?? "") && $0.coverID != avoid }, seed: seed, count: count - fresh.count)
        let picks = fresh + old
        return picks.first?.coverID == avoid ? Array(picks.dropFirst()) : picks
    }

    /// CLA-303: the next time a set changes, after `now`: the end of a loop of `MainArt`,
    /// counted from `artSetAt`, less `artLead`.
    func nextArtLoop(after now: Double) -> Double {
        let period = mainArtSlot * Double(max(mainArt.count, 1))
        let loops = max(1, ((now - artSetAt + Self.artLead) / period).rounded(.down) + 1)
        return artSetAt + loops * period - Self.artLead
    }

    /// CLA-303: after each action. A set that (re)started on the screen starts its clock and
    /// picks the next set. While the covers change set, the next change is due at the end of
    /// the loop; otherwise nothing is due.
    mutating func armArtLoop(now: Double, restarted: Bool, seed: () -> Int) {
        if restarted || artSetAt == 0 { artSetAt = now }
        guard artRenews else { artLoopUntil = 0; nextArt = []; return }
        let pool = artPool
        if restarted || nextArt.isEmpty || pool.count != nextArtPool {
            if restarted || nextArt.isEmpty { nextArtSeed = seed() }  // a grown pool keeps the seed
            nextArt = Self.artSet(pool, skip: Set(mainArt.compactMap(\.coverID)), avoid: mainArt.last?.coverID, seed: nextArtSeed, count: mainArtCount)
            nextArtPool = pool.count
        }
        if restarted || artLoopUntil == 0 { artLoopUntil = nextArtLoop(after: now) }
    }

    /// CLA-303: the next set takes over; `refreshArt` keeps it (same seed, skip and avoid).
    mutating func renewArt() {
        guard artRenews, !nextArt.isEmpty else { artLoopUntil = 0; return }
        artSkip = Set(mainArt.compactMap(\.coverID))
        artAvoid = mainArt.last?.coverID
        artSeed = nextArtSeed
        artPicked = nextArtSeed  // CLA-315: this set stays as the pool grows, as a picked one
        mainArt = nextArt
        nextArt = []
        artLoopUntil = 0
    }

    /// CLA-202: with no covers of its own yet, the main menu keeps the remembered ones. Once it
    /// has its own, they take over and the remembered ones are forgotten. When they are the same
    /// covers, they keep the remembered order, so the panel does not fade to itself.
    mutating func takeOverRemembered(_ picks: [Track]) -> [Track] {
        guard !rememberedArt.isEmpty else { return picks }
        guard !picks.isEmpty else { return rememberedArt.map(\.track) }
        let order = rememberedArt.map(\.coverID)
        rememberedArt = []
        guard Set(picks.compactMap(\.coverID)) == Set(order) else { return picks }
        return picks.sorted { (order.firstIndex(of: $0.coverID ?? "") ?? 0) < (order.firstIndex(of: $1.coverID ?? "") ?? 0) }
    }

    /// CLA-202: the main menu covers to keep for the next launch: the ones that show, while
    /// signed in, and only covers that `CoverDisk` keeps (Apple's image server). No song names or
    /// other library data. Empty when signed out, so the app forgets them.
    public var coversToRemember: [RememberedCover] {
        guard signedIn else { return [] }
        return mainArt.compactMap { track in
            track.coverID.map { RememberedCover(coverID: $0, largeCoverID: track.largeCoverID) }
        }.filter(\.allowed)
    }

    /// Up to `count` tracks with distinct covers, in a random order that `seed` sets.
    static func albums(_ tracks: [Track], seed: Int, count: Int) -> [Track] {
        var seen: Set<String> = []
        var pool: [(key: UInt64, id: String, track: Track)] = []
        for track in tracks {
            guard let id = track.coverID, seen.insert(id).inserted else { continue }
            pool.append((mix(seed, id), id, track))
        }
        pool.sort { $0.key != $1.key ? $0.key < $1.key : $0.id < $1.id }
        return pool.prefix(count).map(\.track)
    }

    /// A stable hash of the seed and a cover ID (FNV-1a). Swift's `Hasher` changes with each launch.
    static func mix(_ seed: Int, _ id: String) -> UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325 ^ UInt64(truncatingIfNeeded: seed)
        for byte in id.utf8 { h = (h ^ UInt64(byte)) &* 0x100_0000_01b3 }
        return h
    }

    /// How a change from screen `a` to screen `b`, either way, moves. `whole` is true when one
    /// of them is a half screen and the other is not. `fly` is false when the cover cannot fly
    /// to Now Playing (`canFly`): then that change pushes.
    public static func move(between a: Screen, and b: Screen, whole: Bool, fly: Bool = true) -> NavMove {
        func isPanel(_ s: Screen) -> Bool { if case .albumPanel = s { true } else { false } }
        func either(_ x: (Screen) -> Bool, _ y: (Screen) -> Bool) -> Bool { (x(a) && y(b)) || (y(a) && x(b)) }
        if whole && either({ $0 == .main }, { $0 == .coverFlow }) { return .doors }
        if either({ $0 == .coverFlow }, isPanel) { return .flip }
        if fly && either({ isPanel($0) || $0 == .coverFlow }, { $0 == .now }) { return .fly }
        return .push
    }

    /// The screen's list is already in the state, so it opens without a read.
    public func isLoaded(_ screen: Screen) -> Bool {
        switch screen {
        case .playlists: playlistsLoaded
        case .artists: artistsLoaded
        case .tracks(let id), .albumPanel(let id), .nowLoading(let id): loadedTracks.contains(id)
        case .albums, .coverFlow, .yourMusic: loadedTracks.contains(albumsList)
        default: true
        }
    }

    /// The `readAt` key of a list screen: the playlist ID that it reads, or "" for the playlist list.
    /// `albums` is the list that Albums, Cover Flow and setup read (`albumsList`).
    public static func readKey(_ screen: Screen, albums: String = Playlist.likedSongsID) -> String {
        switch screen {
        case .tracks(let id), .albumPanel(let id), .nowLoading(let id): id  // an album reads all its songs (CLA-46)
        case .albums, .coverFlow, .yourMusic: albums  // setup reads it first
        default: ""
        }
    }
    /// The `readAt` key of a list screen on the active service.
    public func readKey(_ screen: Screen) -> String { Self.readKey(screen, albums: albumsList) }

    /// A playlist's tracks. For an album ID, all songs of the album in album order, once read
    /// (CLA-46). Before that, its songs in Liked Songs in disc and track order, so the album's
    /// cover and a playing song from it can show.
    public func tracks(in playlist: String) -> [Track] {
        // CLA-365: offline, downloaded songs only. Every list, album, Cover Flow and the main
        // menu covers read songs here, so they follow.
        guard features.offlineMode, let set = offlineBox.value.filter else { return allTracks(in: playlist) }
        return albumLists.downloaded(playlist) { allTracks(in: playlist).filter(set.has) }
    }

    /// A playlist's tracks with no offline filter (CLA-365): the song that plays, and the reads
    /// that compare a new answer with the list.
    func allTracks(in playlist: String) -> [Track] {
        if let list = library.first(where: { $0.id == playlist }) { return list.tracks }
        if Playlist.outsideArtistName(playlist) != nil { return outsideArtistSongs(playlist) }  // CLA-250 step E
        guard Album.isID(playlist) else { return [] }
        return albumSongs(playlist)
    }

    /// The songs of album `id` in `albumsList`, in album order; CLA-250: for an album that only
    /// playlist songs have, with the Library setting All, its songs in the All list.
    func albumSongs(_ id: String) -> [Track] {
        let songs = Album.songs(id, in: libraryByAlbum[id] ?? [])
        guard songs.isEmpty && albumsHaveAll else { return songs }
        return Album.songs(id, in: outsideByAlbum[id] ?? [])
    }

    /// An album in Liked Songs, by its URI, with the artist as `albums` gives it. When its last
    /// song left Liked Songs, the album from its read songs (CLA-49), or of a kept track (such
    /// as the playing one), so the title bar, the song panel and Now Playing keep its name.
    public func album(_ id: String) -> Album? {
        let read = Album.isID(id) ? library.first(where: { $0.id == id })?.tracks : nil
        let track = libraryByAlbum[id]?.first
            ?? (albumsHaveAll ? outsideByAlbum[id]?.first : nil)  // CLA-250
            ?? read?.first { $0.album?.id == id } ?? extraTracks.first { $0.album?.id == id }
        guard let track, var album = track.album else { return nil }
        if album.artist == nil { album.artist = track.artist.isEmpty ? nil : track.artist }
        // CLA-333: an outside album keyed by its picture: the artist line its songs share.
        if albumsHaveAll, OutsideAlbum.hasPicture(id), let songs = outsideByAlbum[id], !songs.isEmpty {
            album.artist = OutsideAlbum.artist(songs.map { $0.album?.artist ?? $0.artist }) ?? album.artist
        }
        if let look = joinedLook(id) { album.name = look.name; album.artist = look.artist ?? album.artist }  // CLA-340
        return album
    }

    /// CLA-340: for an outside album that a library album joins, that library album's name and
    /// album artist (nil artist when it has none), which the joined entry shows.
    func joinedLook(_ id: String) -> (name: String, artist: String?)? {
        guard albumsHaveAll else { return nil }
        let joins = libraryJoins
        guard !joins.isEmpty, let own = joins.filter({ $0.value.outside == id }).keys.min(),
              let album = libraryByAlbum[own]?.first?.album else { return nil }
        return (album.name, album.artist.flatMap { $0.isEmpty ? nil : $0 })
    }

    /// The albums in Liked Songs, each once: names that start with a number or a symbol first,
    /// then A to Z, with no regard to case or accents. An album with no album artist from
    /// Spotify takes the artist of its first song.
    public var albums: [Album] { albumLists.albums { makeAlbums() } }
    private func makeAlbums() -> [Album] {
        var found: [String: Album] = [:]
        var order: [String] = []
        // CLA-333: the artist lines of the songs of each outside album keyed by its picture.
        var lines: [String: [String]] = [:]
        for track in albumTracks {
            guard var album = track.album else { continue }
            if OutsideAlbum.hasPicture(album.id) { lines[album.id, default: []].append(album.artist ?? track.artist) }
            guard found[album.id] == nil else { continue }
            if album.artist == nil { album.artist = track.artist.isEmpty ? nil : track.artist }
            found[album.id] = album
            order.append(album.id)
        }
        for (id, songs) in lines {
            guard var album = found[id] else { continue }
            album.artist = OutsideAlbum.artist(songs) ?? album.artist
            found[id] = album
        }
        // CLA-340 (CTO on #917): a joined entry keeps the outside album's ID and all its songs, and
        // shows the library album's name and album artist (Apple's own, as the library entry
        // showed before), else the outside line. The join needs the same title (`SortKey`), and
        // the order sorts by the title's `SortKey` and the ID only, so the entry does not move
        // when a hold-Center add joins it.
        if albumsHaveAll {
            for (own, join) in libraryJoins.sorted(by: { $0.key > $1.key }) {  // the lowest library ID wins, as in `joinedLook`
                guard var album = found[join.outside], let look = libraryByAlbum[own]?.first?.album else { continue }
                album.name = look.name
                if let artist = look.artist, !artist.isEmpty { album.artist = artist }
                found[join.outside] = album
            }
        }
        // CLA-365: offline, only albums with a downloaded song (`tracks(in:)` filters).
        let shown = features.offlineMode && offlineBox.value.filter != nil
            ? order.filter { !tracks(in: $0).isEmpty } : order
        let keyed = shown.compactMap { found[$0] }.map { album -> (key: Album.SortKey, album: Album) in
            (Album.SortKey(album.name), album)
        }
        return keyed.sorted { ($0.key, $0.album.id) < ($1.key, $1.album.id) }.map(\.album)
    }

    /// CLA-250: Albums and Cover Flow also show the albums of the playlist songs that are not in
    /// the library, where the service has the Library setting (`LibraryWords.songsScopeRow`) and
    /// it is All. With "Library only", or before the All list is read, only the library's albums.
    public var albumsHaveAll: Bool { words.songsScopeRow && songsScope == .all }

    /// CLA-259: the Artists setting counts: the service has the row, the account plays catalog
    /// songs, and the setting is Popular.
    public var artistsOpenPopular: Bool { words.artistShowsRow && catalogPlays && artistShows == .popular }

    /// CLA-259: the list that the artist row `id` opens and plays: its popular songs with
    /// `artistsOpenPopular`, else its own songs (`id`). CLA-395: offline with downloaded music
    /// only (`downloadedOnly`) its own songs too: the popular songs come from the catalog.
    public func artistList(_ id: String) -> String {
        artistsOpenPopular && !downloadedOnly ? Playlist.popularArtistID(id) : id
    }

    /// The songs that Albums and Cover Flow group into albums: `albumsList`'s, then with
    /// `albumsHaveAll` the `outsideTracks`.
    var albumTracks: [Track] {
        let library = allTracks(in: albumsList)  // CLA-365: the albums are filtered at the end (`makeAlbums`)
        guard albumsHaveAll else { return library }
        // CLA-340: a joined library album's songs show under the outside album (`outsideTracks`).
        let joins = libraryJoins
        return (joins.isEmpty ? library : library.filter { joins[$0.album?.id ?? ""] == nil }) + outsideTracks
    }

    /// CLA-340: the library albums that show as an outside album, by library album ID. Empty
    /// unless Albums and Cover Flow show the playlist songs' albums (`albumsHaveAll`).
    var libraryJoins: [String: LibraryJoin.Join] {
        albumLists.libraryJoins {
            guard albumsHaveAll else { return [:] }
            return LibraryJoin.joins(library: allTracks(in: albumsList), outside: playlistOnlyTracks)
        }
    }

    /// The All list's songs whose album is not a library album (before any join).
    private var playlistOnlyTracks: [Track] {
        let ids = Set(allTracks(in: albumsList).compactMap { $0.album?.id })
        return albumsAllTracks.filter { $0.album.map { !ids.contains($0.id) } ?? false }
    }

    /// #1340 (Jason, 23:02 and 23:05 JST 12-24): the songs that Albums and Cover Flow group into
    /// the albums from outside the library: the All list, then the Favorite Songs songs that it
    /// does not have (Favorite Songs stays out of the All list, CLA-200). A song in Favorite Songs
    /// and in the library or another playlist has the same ID there, so it is never a second
    /// copy. Only for the albums: Songs, Shuffle Songs, Artists and the queues read the All list.
    /// None before the All list is read, as the playlist songs; a read All list with no songs
    /// still takes them (Codex on #1349: an account whose only songs are in Favorite Songs).
    var albumsAllTracks: [Track] {
        let all = allTracks(in: Playlist.allSongsID)
        let favorites = allTracks(in: Playlist.likedSongsID)
        guard loadedTracks.contains(Playlist.allSongsID), !favorites.isEmpty else { return all }
        let ids = Set(all.map(\.id))
        return all + favorites.filter { !ids.contains($0.id) }
    }

    /// CLA-250: the songs of the All list (`Playlist.allSongsID`) whose album is not a library
    /// album. A song joins a library album, and is left out here, when the album has the same
    /// name (case and accents aside) and the song's artist is the album's artist or the artist
    /// of one of its library songs, so an album partly in the library is one row, with its
    /// library songs only. Empty until the All list is read.
    var outsideTracks: [Track] { albumLists.outside { makeOutsideTracks() } }
    /// `albumsList`'s songs by album ID (CLA-250: one look-up, not a walk of the list).
    var libraryByAlbum: [String: [Track]] {
        // CLA-365: never filtered offline: a library reread writes album lists from it.
        albumLists.libraryByAlbum { Dictionary(grouping: allTracks(in: albumsList).filter { $0.album != nil }) { $0.album?.id ?? "" } }
    }
    /// `outsideTracks` by album ID.
    var outsideByAlbum: [String: [Track]] {
        albumLists.outsideByAlbum { Dictionary(grouping: outsideTracks.filter { $0.album != nil }) { $0.album?.id ?? "" } }
    }
    private func makeOutsideTracks() -> [Track] {
        let all = albumsAllTracks  // #1340: with the Favorite Songs songs that All does not have
        guard !all.isEmpty else { return [] }
        let library = allTracks(in: albumsList)
        let ids = Set(library.compactMap { $0.album?.id })
        let key = Album.joinKey
        var joins: Set<String> = []
        for track in library {
            guard let album = track.album else { continue }
            joins.insert(key(album.name, track.artist))
            if let artist = album.artist { joins.insert(key(album.name, artist)) }
        }
        // CLA-340: the outside albums that a library album joins keep all their songs.
        let joined = libraryJoins
        let shown = Set(joined.values.map(\.outside))
        var outside = all.filter { track in
            guard let album = track.album, !ids.contains(album.id) else { return false }
            return shown.contains(album.id) || !joins.contains(key(album.name, track.artist))
        }
        guard !joined.isEmpty else { return outside }
        // The joined library album's own songs join them, each song once: a song that the
        // playlist has too (a hold-Center add keeps the playlist's copy) shows as that copy, the
        // one that was on screen and may be playing (CLA-338: the resume spot plays by its ID).
        // Codex on #917: a kept copy with no cover takes the owned song's cover.
        var had: [String: [Track]] = [:], at: [String: [Int]] = [:]
        for (i, track) in outside.enumerated() {
            guard let id = track.album?.id, shown.contains(id) else { continue }
            had[id, default: []].append(track); at[id, default: []].append(i)
        }
        for track in library {
            guard let album = track.album, let join = joined[album.id] else { continue }
            let same = had[join.outside, default: []]
            if let k = same.firstIndex(where: { LibraryJoin.sameSong($0, track) }) {
                let places = at[join.outside, default: []]  // the copies from `outside`, then the songs added here
                if k < places.count, outside[places[k]].coverID == nil {
                    let i = places[k]
                    outside[i].coverID = track.coverID
                    outside[i].largeCoverID = outside[i].largeCoverID ?? track.largeCoverID
                }
                continue
            }
            var song = track
            song.album = Album(id: join.outside, name: same.first?.album?.name ?? album.name, artist: track.artist)
            outside.append(song)
            had[join.outside, default: []].append(song)
        }
        return outside
    }

    /// CLA-220: Cover Flow's covers: the albums, and with the setting All (where the service has
    /// it) the playlists too, mixed in the same order by name. A playlist is an `Album` with the
    /// playlist's ID and name and no artist; its songs, Play and the song panel go by that ID,
    /// as for an album. Only Cover Flow reads this list; the skins' labels say "Playlist".
    public var coverFlowAlbums: [Album] { albumLists.coverFlow { makeCoverFlowAlbums() } }
    private func makeCoverFlowAlbums() -> [Album] {
        let playlists = coverFlowPlaylists.map { Album(id: $0.id, name: $0.name) }
        guard !playlists.isEmpty else { return albums }
        let keyed = (albums + playlists).map { (key: Album.SortKey($0.name), album: $0) }
        return keyed.sorted { ($0.key, $0.album.id) < ($1.key, $1.album.id) }.map(\.album)
    }

    /// CLA-333: the place in `albums` (Cover Flow's) of album `id`, or of the album its old
    /// artist-line ID moved to (`OutsideAlbum.moved`), so Cover Flow stays on the same album.
    func coverFlowIndex(of id: String, in albums: [Album]) -> Int? {
        if let index = albums.firstIndex(where: { $0.id == id }) { return index }
        // CLA-340: a library album shown as its outside album; an outside album whose playlist
        // songs left, shown as its library album.
        let moved = libraryJoins[id]?.outside ?? OutsideAlbum.moved(id, in: albumTracks)
            ?? (OutsideAlbum.hasPicture(id) ? LibraryJoin.libraryAlbum(forOutside: id, in: allTracks(in: albumsList)) : nil)
        guard let moved else { return nil }
        return albums.firstIndex { $0.id == moved }
    }

    /// CLA-220: the playlists that Cover Flow shows: none with Albums only or where the service
    /// has no playlist covers (Spotify, On This Mac).
    var coverFlowPlaylists: [Playlist] {
        guard coverFlowPlaylistsShown else { return [] }
        return library.filter { !Playlist.isHidden($0.id) && showsOffline(playlist: $0.id) }  // CLA-365
    }

    /// Cover Flow shows playlists at all (Apple Music, the setting All).
    var coverFlowPlaylistsShown: Bool { words.coverFlowPlaylists && coverFlowShows == .all }

    /// A Cover Flow cover by its ID: an album (`album(_:)`), or a playlist that Cover Flow shows.
    public func coverFlowItem(_ id: String) -> Album? {
        if Album.isID(id) { return album(id) }
        return coverFlowPlaylists.first { $0.id == id }.map { Album(id: $0.id, name: $0.name) }
    }

    /// The name of a song list for its title bar and its row: a playlist, the liked list,
    /// "Songs" (card BN) or an artist. Nil for an unknown ID.
    public func listName(_ id: String) -> String? {
        if id == Playlist.likedSongsID { return likedSongsName }
        if id == Playlist.songsID { return "Songs" }
        if id == Playlist.allSongsID { return "Songs" }  // CLA-223: the Songs setting All
        if let artist = Playlist.popularArtistBase(id) { return listName(artist) }  // CLA-259
        if Playlist.isArtistID(id) { return artistRows.first { $0.id == id }?.name ?? Playlist.outsideArtistName(id) }
        return library.first { $0.id == id }?.name
    }

    /// The track in its playlist, else in `extraTracks`.
    public func track(_ ref: TrackRef) -> Track? {
        allTracks(in: ref.playlist).first { $0.id == ref.track } ?? extraTracks.first { $0.id == ref.track }  // CLA-365: also offline
    }

    /// CLA-170: while the details of the current song are being read, Now Playing keeps the
    /// earlier song's words (empty with none), as the cover keeps the earlier cover. Nil when
    /// the song is known, or its read failed or never ran: then the service name shows.
    /// CLA-170: a read has been silent for `readWait` seconds, so `.tick` must drop it.
    public func readOverdue(at now: Double) -> Bool { readsPending.values.contains { now - $0 >= readWait } }

    public func waitingWords(_ ref: TrackRef) -> NowWords? {
        guard track(ref) == nil, readsPending[ref.track] != nil else { return nil }
        return heldWords ?? NowWords(title: "", artist: "")
    }

    /// This platform has Spotify: not the phone, not the store app.
    var hasSpotify: Bool { features.services.contains(.spotify) }
    /// The way to another service from Apple Music's dead ends: "Use Spotify" on the Mac, "Pick
    /// Your Music" in the store app (On This Mac), none on the phone.
    var otherService: [Row] { hasSpotify ? [.useSpotify] : features.serviceChoice ? [.pickYourMusic] : [] }

    /// The Settings rows. CLA-196: Body above Color, only with `bodyOn`.
    /// CLA-365: the Settings row Offline Mode, right after Repeat (the seam that CLA-373's
    /// grouped list uses too). The phone only.
    var offlineModeRows: [Row] { features.offlineMode ? [.offlineMode] : [] }

    var settingsRows: [Row] {
        if features.settingsGroups { return groupedSettingsRows }
        var rows: [Row] = features.serviceChoice ? [.service] : []
        rows += [.shuffle, .repeatMode]  // CLA-219: no Album Art row
        rows += offlineModeRows  // CLA-365 (CTO, CLA-373 groups): right after Repeat
        if words.songsScopeRow { rows.append(.songsScope) }  // CLA-223: after Repeat
        if words.coverFlowPlaylists { rows.append(.coverFlowShows) }  // CLA-220: where Album Art was
        if words.artistShowsRow && catalogPlays { rows.append(.artistShows) }  // CLA-259: after Cover Flow
        if bodyOn { rows.append(.body) }
        if features.colorChoice { rows.append(.deviceColor) }  // the phone is always black
        if features.screenGlassChoice { rows.append(.screenGlass) }  // CLA-227: before Clicker
        if features.brightness { rows.append(.brightness) }  // CLA-360: after Screen, before Screen On
        if features.keepScreenOn { rows.append(.keepScreenOn) }  // CLA-226: after Screen
        rows.append(.clicker)
        if features.lockScreen { rows.append(.lockScreen) }  // CLA-224
        if features.audioBadge { rows.append(.audioQuality) }  // CLA-272: after Lock Screen
        if features.menuBar { rows.append(.menuBar) }
        rows.append(.about)
        // Paid flow (Jason 17:25 JST 12-07): a launch build has Sign in / Sign out, no Log out.
        // CLA-275: no Log out row on the iPhone.
        if launchBuild { rows.append(activated ? .signOut : .signIn) } else if service != .local && features.settingsLogOut { rows.append(.logOut) }
        return rows
    }

    public func rows(for frame: Frame) -> [Row] {
        switch frame.screen {
        case .login: restoring ? [] : [.logIn]
        case .main:
            (current == nil ? [] : [.nowPlaying])
                + (words.libraryRows
                    ? [.coverFlow, .playlists, .artists, .albums, .songs, .shuffleSongs]  // card BN
                    : [.coverFlow, .playlists, .artists, .albums, .likedSongs, .shuffleSongs])  // CLA-195
                + (searchOn && features.search ? [.search] : []) + [.settings]  // CLA-183, card CS; CLA-202
        case .playlists:
            // Card BN: Favorite Songs first. Card CR: none On This Mac, whose read has no favorites.
            // CLA-365: offline, Favorite Songs shows unless its read songs hold no downloaded one.
            (words.libraryRows && service != .local && (!downloadedOnly || !loadedTracks.contains(Playlist.likedSongsID)
                || !tracks(in: Playlist.likedSongsID).isEmpty) ? [.playlist(Playlist.likedSongsID)] : [])
                + library.filter { !Playlist.isHidden($0.id) && showsOffline(playlist: $0.id) }.map { .playlist($0.id) }  // CLA-365
        case .artists: artistRows.filter { showsOffline(artist: $0) }.map { .artist($0.id) }  // CLA-250 step E; CLA-365
        case .albums: albums.map { .album($0.id) }
        case .coverFlow: coverFlowAlbums.map { .album($0.id) }  // CLA-220: a playlist's row has its ID
        case .tracks(let pl), .albumPanel(let pl): tracks(in: pl).map { .track($0.id) }
        // No Skin row: 1.0 has only the Pocket skin. Dark and Aqua come later (design doc).
        // CLA-174: no Now Playing Bar row; the saved setting still shows the bar.
        // Card CR: On This Mac has no account, so no Log out.
        // CLA-202: the phone has one service and no menu bar icon.
        case .settings: settingsRows
        case .confirm: [.cancel, launchBuild ? .confirmSignOut : .confirmLogOut]
        case .color: shownBody.colors.map { .color($0) }
        case .pickBody: DeviceBody.allCases.map { .pickBody($0) }
        case .auth: [.openBrowser, .cancel]
        case .loginFailed: [.tryAgain, .cancel]
        case .spotifyApp: [.getSpotifyApp]
        // Card BM, change 259: Apple Music has "Use Spotify" in place of "Log out".
        // The store app has no Spotify: "Pick Your Music" in its place (Codex on #634), so On This Mac stays reachable.
        case .premium: [.checkPremium, .getPremium] + (service == .spotify ? [.premiumLogOut] : otherService)
        case .pickMusic:  // card CR: On This Mac is the third row. The store app: no Spotify row.
            ((appleMusicFirst ? [.appleMusic, .spotify] : [.spotify, .appleMusic]) + [.local])
                .filter { features.services.contains($0) }.map { .pickService($0) }
        case .accessOff: [.openPrivacy] + otherService  // CLA-202
        case .noSongs: [.checkLibrary, .pickYourMusic]  // card CR
        case .search: searchResults.map(Row.init)  // CLA-183
        case .betaSoon, .betaNew: [.getNewBeta, .later]
        case .activate:  // card BW
            switch activateStep {
            case .join: [.openActivate]
            case .browserOpen: [.openActivateAgain, .cancelActivate]
            case .checkMail: [.sendAgain, .useAnotherEmail]
            case .stopped: [.checkMail, .sendAgain, .useAnotherEmail]
            case .confirmed: []  // a press goes on to Your Music
            case .full, .off: [.checkMail]
            case .mailBusy, .offline: [.tryActivateAgain]
            }
        case .betaEnded: [.getNewBeta, .quit]
        case .licenses: License.all.indices.map { .license($0) }
        case .activation: [.activatedAs]
        case .about, .now, .hello, .yourMusic, .loggedIn, .license, .pay, .nowLoading, .brightness: []
        case .settingsGroup(let group): rows(in: group)  // CLA-373
        }
    }

    /// CLA-373: the iPhone's top Settings list: Shuffle, Repeat, Offline Mode (`offlineModeRows`),
    /// the groups that have a row to show, Lock Screen, About. Sign in / Sign out as the flat list.
    var groupedSettingsRows: [Row] {
        var list: [Row] = [.shuffle, .repeatMode] + offlineModeRows
        list += SettingsGroup.allCases.filter { !rows(in: $0).isEmpty }.map { .settingsGroup($0) }
        if features.lockScreen { list.append(.lockScreen) }  // CLA-224
        list.append(.about)
        if launchBuild { list.append(activated ? .signOut : .signIn) }
        return list
    }

    /// CLA-373: one group's rows, each behind the switch it had in the flat list.
    func rows(in group: SettingsGroup) -> [Row] {
        var rows: [Row] = []
        switch group {
        case .music:  // Library, Artists, Cover Flow, Audio Quality
            if words.songsScopeRow { rows.append(.songsScope) }  // CLA-223
            if words.artistShowsRow && catalogPlays { rows.append(.artistShows) }  // CLA-259
            if words.coverFlowPlaylists { rows.append(.coverFlowShows) }  // CLA-220
            if features.audioBadge { rows.append(.audioQuality) }  // CLA-272
        case .screen:  // Color (the Screen setting), Brightness, Stay On (Screen On)
            if features.screenGlassChoice { rows.append(.screenGlass) }  // CLA-227
            if features.brightness { rows.append(.brightness) }  // CLA-360
            if features.keepScreenOn { rows.append(.keepScreenOn) }  // CLA-226
        case .wheel:  // Color (the wheel's color), Clicker, Haptics
            if features.wheelColor { rows.append(.wheelColor) }
            rows.append(.clicker)
            if features.haptics { rows.append(.haptics) }
        }
        return rows
    }

    /// The first album of the next letter (`step` 1) or of the previous one (`step` -1) from
    /// index `i` of `albums`, which are in A to Z order. On the last letter it stays, and on
    /// the first letter it goes to the first album.
    static func letterJump(from i: Int, by step: Int, in albums: [Album]) -> Int {
        let letters = albums.map { Album.letter($0.name) }
        func start(_ j: Int) -> Int {  // the first album of the letter at j
            var j = j
            while j > 0 && letters[j - 1] == letters[j] { j -= 1 }
            return j
        }
        if step > 0 {
            let next = letters[i...].firstIndex { $0 != letters[i] }
            return next ?? i
        }
        let here = start(i)
        return here > 0 ? start(here - 1) : 0
    }

    /// The cover ID of each album in Liked Songs, by album ID: the cover of its first song
    /// that has one. Cover Flow draws the albums with these.
    /// Smooth moves C1: kept in `albumLists` until an input changes (`AlbumListCache.covers`).
    public var albumCovers: [String: String] { albumLists.covers(large: false) { albumCoverIDs(large: false) } }

    /// CLA-202: the large cover ID (`Track.largeCoverID`) of each album that has one, from the
    /// same song as `albumCovers`. The phone draws Cover Flow's covers over 300 pixels.
    public var albumLargeCovers: [String: String] { albumLists.covers(large: true) { albumCoverIDs(large: true) } }

    /// CLA-202: Cover Flow draws the large cover for the albums within this many places of the
    /// middle one (`CoverFlowStrip.largeNear`).
    public static let coverFlowLargeNear = 2

    /// CLA-202: the large cover IDs that Cover Flow draws now: the middle album's and those of
    /// the `coverFlowLargeNear` albums on each side. Empty when Cover Flow does not show. The
    /// phone's cover loader keeps them in memory, so a turn back to them never waits for disk.
    public var coverFlowLargeCovers: Set<String> { coverFlowLargeCovers(at: coverFlowFrame) }

    /// Plan 3 PR 3: `coverFlowLargeCovers` for Cover Flow's frame `frame` (nil: none). `pos`:
    /// where the strip shows during a drag, a coast or the thumb's follow (nil: at rest on
    /// `frame.sel`); `CoverFlowStrip` draws the large covers around `pos` rounded.
    func coverFlowLargeCovers(at frame: Frame?, pos: Double? = nil) -> Set<String> {
        guard let frame else { return [] }
        let list = coverFlowAlbums  // CLA-220: with the playlists in it
        guard !list.isEmpty else { return [] }
        let large = albumLargeCovers, near = Self.coverFlowLargeNear
        let last = list.count - 1, mid = min(max(pos.map { Int($0.rounded()) } ?? frame.sel, 0), last)
        return Set(list[max(0, mid - near)...min(last, mid + near)].compactMap { large[$0.id] })
    }

    /// The small covers on each side of the middle that `CoverFlowStrip` draws.
    public static let coverFlowSmallNear = 7

    /// CLA-235: the cover IDs that Cover Flow draws now, which the cover loader keeps: the small
    /// covers of the middle item and `coverFlowSmallNear` on each side of `coverFlowAlbums`
    /// (playlists included, CLA-220), and with `large` (the phone) `coverFlowLargeCovers`.
    /// Empty when Cover Flow does not show.
    public func coverFlowCovers(large: Bool) -> Set<String> { coverFlowCovers(large: large, at: coverFlowFrame) }

    /// Plan 3 PR 3: `coverFlowCovers` for Cover Flow's frame `frame` (nil: none). `pos`: where
    /// the strip shows during a drag, a coast or the thumb's follow (nil: at rest on
    /// `frame.sel`). Between two places `CoverFlowStrip` draws `coverFlowSmallNear` beyond each
    /// of the two nearest (its `low...high`), so one more on the far side than at rest.
    func coverFlowCovers(large: Bool, at frame: Frame?, pos: Double? = nil) -> Set<String> {
        guard let frame else { return [] }
        let list = coverFlowAlbums, covers = albumCovers
        var ids: Set<String> = []
        if !list.isEmpty {
            let near = Self.coverFlowSmallNear
            let last = list.count - 1, clamp = { (k: Int) in min(max(k, 0), last) }
            let down = clamp(pos.map { Int($0.rounded(.down)) } ?? frame.sel), up = clamp(pos.map { Int($0.rounded(.up)) } ?? frame.sel)
            for item in list[max(0, down - near)...min(last, up + near)] {
                if let id = covers[item.id] { ids.insert(id) }
            }
        }
        if large { ids.formUnion(coverFlowLargeCovers(at: frame, pos: pos)) }
        return ids
    }

    /// Plan 3 PR 3 (the glide step of the cover ask test): where Cover Flow's strip shows at
    /// `now` while a finger drags it, it coasts, or it follows the thumb; nil at rest. The same
    /// place `PocketCoverFlow` draws (`flowShownPos`, else `wheelShownPos`).
    public func coverFlowShownPos(at now: Double) -> Double? {
        flowShownPos(at: now) ?? wheelShownPos(at: now)
    }

    /// CLA-367 (log only): the albums Cover Flow draws now (as `coverFlowCovers`) that have no
    /// cover ID, so they show the notes. Playlists are left out: many have no cover of their own.
    /// Empty when Cover Flow does not show.
    public var coverFlowAlbumsWithNoCover: Set<String> {
        guard let frame = coverFlowFrame else { return [] }
        let list = coverFlowAlbums, covers = albumCovers
        guard !list.isEmpty else { return [] }
        let sel = min(max(frame.sel, 0), list.count - 1), near = Self.coverFlowSmallNear
        return Set(list[max(0, sel - near)...min(list.count - 1, sel + near)].lazy
            .filter { Album.isID($0.id) && covers[$0.id] == nil }.map(\.id))
    }

    /// CLA-308 (log only): the covers a person can see at rest, each with its album's small
    /// cover: the small covers `coverFlowSmallNear - 1` places on each side of the middle, and
    /// the large covers of `coverFlowLargeCovers` (a large cover shows its album too, Codex on
    /// #967). `CoverFlowStrip` draws one more on each side, fully clear at rest (it fades in
    /// during a glide). Empty when Cover Flow does not show.
    public var coverFlowVisibleCovers: [String: String] {
        guard let frame = coverFlowFrame else { return [:] }
        let list = coverFlowAlbums, covers = albumCovers, large = albumLargeCovers
        guard !list.isEmpty else { return [:] }
        let sel = min(max(frame.sel, 0), list.count - 1), near = Self.coverFlowSmallNear - 1
        var ids: [String: String] = [:]
        for (k, item) in list.enumerated() where abs(k - sel) <= near {
            guard let small = covers[item.id] else { continue }
            ids[small] = small
            if abs(k - sel) <= Self.coverFlowLargeNear, let big = large[item.id] { ids[big] = small }
        }
        return ids
    }

    /// CLA-308: how many places on each side of the middle the phone's cover loader reads
    /// Cover Flow's small covers ahead, so a fast spin finds them in memory. Only the
    /// `coverFlowSmallNear` nearest are drawn.
    public static let coverFlowPreloadNear = 30

    /// CLA-308: the small cover IDs within `near` places of Cover Flow's middle, in the order
    /// to load them: the middle, then outward. `ahead` is the way the spin goes (> 0: later
    /// albums, < 0: earlier ones, 0: no spin yet). With a spin, a place behind counts as twice
    /// as far, so the covers ahead come first. With none, both sides take turns, later first.
    /// Empty when Cover Flow does not show or `near` is 0.
    public func coverFlowPreload(near: Int, ahead: Int) -> [String] {
        guard near > 0, let frame = coverFlowFrame else { return [] }
        let list = coverFlowAlbums, covers = albumCovers
        guard !list.isEmpty else { return [] }
        let sel = min(max(frame.sel, 0), list.count - 1)
        var ids: [String] = [], seen: Set<String> = []
        func add(_ index: Int) {
            guard list.indices.contains(index), let id = covers[list[index].id], seen.insert(id).inserted else { return }
            ids.append(id)
        }
        add(sel)
        if ahead == 0 {
            for d in 1...near { add(sel + d); add(sel - d) }
        } else {
            let way = ahead > 0 ? 1 : -1
            for k in 1...(2 * near) {
                if k <= near { add(sel + way * k) }
                if k % 2 == 0 { add(sel - way * k / 2) }
            }
        }
        return ids
    }

    /// CLA-308 (plan 2, step 2): the order in which the phone's cover loader starts Cover Flow's
    /// loads, at most `CoverFlowLoads.inFlight` at a time: first the middle's large cover (the
    /// one that shows where the strip stops, CTO 12-17), then the drawn small covers (nearest
    /// first, the way of the spin first), then the other large covers (`coverFlowLargeNear`
    /// places, nearest first), then the rest of the ring (`coverFlowPreload` with `near`; 0
    /// after a memory warning: no ring). Each cover once. A cover that leaves this list before
    /// its load starts is never loaded. Empty when Cover Flow does not show.
    /// `now` (plan 3 PR 3, Codex on #1130): while the strip shows away from `sel` (a drag, a
    /// coast, the thumb's follow, where `sel` runs ahead of the spring), the covers it draws
    /// there (`coversInUse`) that the order above lacks come right after the large covers near
    /// `sel`, before the ring: they are on screen now, the ring is only read ahead. So every
    /// Cover Flow cover in use starts through the line, within its limit.
    public func coverFlowLoadOrder(near: Int, ahead: Int, now: Double? = nil) -> [String] {
        guard let frame = coverFlowFrame else { return [] }
        let list = coverFlowAlbums
        guard !list.isEmpty else { return [] }
        var ids: [String] = [], seen: Set<String> = []
        func add(_ id: String?) {
            guard let id, seen.insert(id).inserted else { return }
            ids.append(id)
        }
        let large = albumLargeCovers, sel = min(max(frame.sel, 0), list.count - 1), way = ahead < 0 ? -1 : 1
        add(large[list[sel].id])
        coverFlowPreload(near: Self.coverFlowSmallNear, ahead: ahead).forEach(add)
        for i in [sel] + (1...Self.coverFlowLargeNear).flatMap({ [sel + way * $0, sel - way * $0] })
        where list.indices.contains(i) {
            add(large[list[i].id])
        }
        if let now, let pos = coverFlowShownPos(at: now) {
            let drawn = coverFlowCovers(large: true, at: frame, pos: pos), small = albumCovers
            let last = list.count - 1, span = Self.coverFlowSmallNear + 1
            let low = min(max(Int(pos.rounded(.down)) - span, 0), last), high = max(min(Int(pos.rounded(.up)) + span, last), low)
            let nearest = (low...high).sorted { abs(Double($0) - pos) < abs(Double($1) - pos) }
            for k in nearest { if let id = large[list[k].id], drawn.contains(id) { add(id) } }
            for k in nearest { if let id = small[list[k].id], drawn.contains(id) { add(id) } }
        }
        if near > 0 { coverFlowPreload(near: max(near, Self.coverFlowSmallNear), ahead: ahead).forEach(add) }
        return ids
    }

    func albumCoverIDs(large: Bool) -> [String: String] {
        var covers: [String: String] = [:]
        var seen: Set<String> = []
        for track in albumTracks {
            guard let album = track.album?.id, !seen.contains(album), let cover = track.coverID else { continue }
            seen.insert(album)
            if let id = large ? track.largeCoverID : cover { covers[album] = id }
        }
        // CLA-220: a playlist in Cover Flow shows its own cover. CLA-254 (Jason 16:32 JST 12-13):
        // a playlist with no own picture, such as "Purchased Music", takes the cover of its first
        // song that has one: from its songs in the state when they are read (so it follows a
        // reread), else the one the library found with the list (`coverFromSong`). One look-up
        // per playlist, stopping at the first song with a cover.
        for playlist in coverFlowPlaylists {
            if let cover = Self.coverFlowCover(playlist), let id = large ? cover.large : cover.small { covers[playlist.id] = id }
        }
        return covers
    }

    /// The small and large cover that Cover Flow shows for a playlist (CLA-220, CLA-254, see
    /// `albumCoverIDs`). Nil: no cover.
    static func coverFlowCover(_ playlist: Playlist) -> (small: String, large: String?)? {
        let own = playlist.coverID != nil && !playlist.coverFromSong
        if !own, let song = Playlist.songCover(playlist.tracks) { return song }
        return playlist.coverID.map { ($0, playlist.largeCoverID) }
    }

    /// The big letter that Cover Flow shows during a fast spin: the letter of the album in the
    /// middle. Nil when it is hidden.
    public var coverFlowLetter: String? {
        guard letterUntil > 0, top.screen == .coverFlow else { return nil }
        let list = coverFlowAlbums
        return list.indices.contains(top.sel) ? Album.letter(list[top.sel].name) : nil
    }
}

/// A first-time hint (Round 14 card BA). Each shows once in Clasify's life.
public enum Hint: String, CaseIterable, Sendable {
    /// Change 139: on the first list opened from the main menu, until the first MENU press.
    case menu
    /// Change 176: on Now Playing, after the first song played 10 s, until the first play/pause press.
    case playPause
    /// Change 177: after the play/pause hint, on a later visit to Now Playing, until the first next press.
    case next
    /// The first-run hints (card BA.2, change 238), a queue after the first setup: Play on the
    /// main menu, then Previous or Next on Now Playing, then MENU. In `hintsDone`: that step is
    /// done. Other input only hides the hint (see `AppState.tour`).
    case tourPlay = "tour.play", tourNext = "tour.next", tourMenu = "tour.menu"
    /// CLA-163, card CE.1, only with the hints trial on, last: the menu bar icon glows until
    /// its first click. It has no look on the device: the app draws it in the icon.
    case tourMenuBar = "tour.menuBar"
    /// CLA-163, card CE.1, only with the hints trial on, after MENU: the ⌘ key and "Hold ⌘ and
    /// drag to turn" under the device, until the first ⌘ turn (`Action.deviceTurned`). The app
    /// draws it in its own window.
    case tourTurn = "tour.turn"

    public var isTour: Bool { self == .tourPlay || self == .tourNext || self == .tourMenu || self == .tourMenuBar || self == .tourTurn }
    /// The hint shows on the device: a wheel label and words. Not the menu bar and turn hints.
    public var onDevice: Bool { self != .tourMenuBar && self != .tourTurn }
}

extension Track {
    /// The Songs list's order (card BN): by title in `Playlist.nameOrder`; equal titles keep
    /// their order. The `Library` gives `Playlist.songsID` in this order, so the list and the
    /// player's queue match.
    public static func titleOrder(_ tracks: [Track]) -> [Track] {
        Playlist.byName(tracks, \.title)  // reads off main, PR 1: one key per song
    }

    /// One artist's songs (card BN): by album name in `Playlist.nameOrder`, then disc, then
    /// track number; songs with no number keep their order after the numbered ones.
    public static func artistOrder(_ tracks: [Track]) -> [Track] {
        // Reads off main, PR 1: one key per song. Equal albums: disc, then track number, then their order.
        Playlist.byName(tracks, { $0.album?.name ?? "" }) { a, b in
            (a.disc ?? 1, a.number ?? Int.max) < (b.disc ?? 1, b.number ?? Int.max)
        }
    }
}

extension Row {
    /// CLA-183: the row of one Search result.
    init(_ result: Search.Result) {
        switch result.kind {
        case .artist: self = .artist(result.id)
        case .album: self = .album(result.id)
        case .playlist: self = .playlist(result.id)
        case .song: self = .foundSong(result.id, list: result.list ?? Playlist.libraryID)
        }
    }
}

extension AppState {
    /// CLA-183: library data arrived while Search is open, and the index can be made again
    /// (`Search.rebuildWait`). The app sends `.tick` then.
    public func searchIndexDue(at now: Double) -> Bool {
        searchBox.value.stale && searchIndex != nil && now - searchBox.value.builtAt >= Search.rebuildWait
    }
}

extension Search {
    /// CLA-183, card CS: the letter strip under Search's list, as decor.
    public static let stripLetters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
    /// The strip's letter: the last typed character that is on the strip (é shows E), else A.
    public static func stripIndex(_ query: String) -> Int {
        for c in query.reversed() {
            if let base = fold(String(c)).uppercased().first, let i = stripLetters.firstIndex(of: base) { return i }
        }
        return 0
    }
    /// CTO on #457: the shortest time between two makes of the index while reads arrive, in
    /// seconds. One make takes about 0.26 s on 10,000 songs in a debug build.
    public static let rebuildWait = 1.0
    /// CLA-183: the longest query, in characters.
    public static let maxQuery = 40
    /// A key that types on Search: a letter (also é, ñ, ü), a number or a space. Input methods
    /// (Japanese, Chinese, Korean) are a known limit: the device takes keys, not a text field.
    public static func types(_ c: Character) -> Bool { c.isLetter || c.isNumber || c == " " }
}

/// CLA-202: the launch read-ahead's state (`readAheads`).
struct ReadAheadState: Equatable, Sendable {
    /// The list that the read-ahead waits on: a list ID, or the read key of the playlist list or the artists.
    var reading: String?
    /// The lists whose read-ahead failed. Not tried again until the next sign-in or launch.
    var skipped: Set<String> = []
    /// CLA-335: the All list, read at launch together with Albums (not the `reading` key).
    /// When its read ends with no list, it is skipped too.
    var alongside: String?
}

/// CLA-183: Search's part of AppState.
struct SearchState: Equatable, Sendable {
    var query = ""
    var results: [Search.Result] = []
    var picked = false
    var index: Search.Index?
    /// The list that Search's quiet read waits on (`searchReads`): a list ID, or the read key of
    /// the playlist list or the artists. It stays set after Search closes, until the answer.
    var reading: String?
    /// The lists whose quiet read failed while Search is open. Cleared when it closes.
    var skipped: Set<String> = []
    /// When `index` was made, and whether library data arrived after that.
    var builtAt: Double = 0, stale = false
}

/// CLA-306: the Cover Flow finger's state (`AppState.flowGesture`), kept on the heap.
struct FlowState: Equatable, Sendable {
    var gesture: FlowGesture?
    var token = 0
    var caught = false
    /// CLA-369: the direction of the last Cover Flow wheel step (-1 or 1; 0 before one).
    var stepSign = 0
    /// CLA-370: the thumb's follow of the strip (`AppState.wheelFollow`).
    var follow: WheelFollow?
}

/// A value kept on the heap, so the struct that holds it stays one pointer bigger only.
indirect enum Heap<Value: Equatable & Sendable>: Equatable, Sendable {
    case boxed(Value)
    init(_ value: Value) { self = .boxed(value) }
    var value: Value {
        get { switch self { case .boxed(let v): v } }
        set { self = .boxed(newValue) }
    }
}

/// CLA-203: one launch's play use, for `app_closed`. Counts only; no names or IDs.
public struct LaunchUse: Equatable, Sendable {
    /// Starts of the music and stops of it, by any way (a loss of control and the quit are not
    /// pauses); myPod Next and Prev presses on a song.
    public var plays = 0, pauses = 0, skips = 0
    /// The longest time from a stop (any cause) to the next start, in seconds, and the open one.
    public var longestPause = 0.0, pausedAt: Double?
    /// Losses of control (`control_lost`) while music played, and while it was paused.
    public var stopsPlaying = 0, stopsPaused = 0
    /// Seconds of music that the Spotify app on this Mac played outside myPod (`.outsideMusic`).
    public var outsideSeconds = 0.0
    /// The last action was a `.playbackFailed` that stopped the music, counted as a pause. Apple
    /// Music sends its `.controlLost` just after; that loss takes the pause back.
    var lastFailStop = false

    public init() {}
}

/// Paid flow: a mark in the free count of a Mac that was joined: "locked." (a refund or a
/// replaced Mac) or "out." (Sign out). It makes the pay screen ask the Mac to join again.
func isRejoinMark(_ id: String) -> Bool { id.hasPrefix("locked.") || id.hasPrefix("out.") }

/// CLA-202: one main menu cover from the last session: only its addresses on Apple's image
/// server, nothing else of the song.
public struct RememberedCover: Equatable, Sendable, Codable {
    public var coverID: String
    public var largeCoverID: String?
    public init(coverID: String, largeCoverID: String? = nil) {
        self.coverID = coverID
        self.largeCoverID = largeCoverID
    }
    /// Both addresses are covers that `CoverDisk` keeps.
    var allowed: Bool { CoverDisk.keeps(coverID) && (largeCoverID.map(CoverDisk.keeps) ?? true) }
    /// A stand-in track that carries only the covers, for `mainArt`.
    var track: Track {
        Track(id: "remembered:" + coverID, title: "", artist: "", duration: 0, coverID: coverID, largeCoverID: largeCoverID)
    }
}

/// CLA-257: a cover tap's first step: its token, and the stack and song it left, so its
/// `.nowCoverFly` acts only when nothing changed since.
struct CoverTap: Equatable, Sendable {
    let token: Int
    var stack: [Frame]
    let current: TrackRef
}

/// CLA-257: the song that a cover tap's panel selects when the panel's read comes in.
struct PanelSong: Equatable, Sendable {
    let album: String
    let song: Track
}

/// CLA-278: at most this many MENU steps for one held MENU. A stack is never this deep; the cap
/// only keeps a step that changes nothing from looping.
let holdHomeSteps = 20

extension AppState {
    /// CLA-278: screens where a held MENU does not go to the main menu but is one MENU: their
    /// MENU cancels a step of a flow, or does nothing at all: pay, the login steps (also a login after a service switch), Activate,
    /// Premium, the Spotify app card, the music pick, access off and the ended beta.
    static let holdStays: [Screen] = [
        .pay, .login, .auth, .loginFailed, .loggedIn, .yourMusic, .activate, .premium, .spotifyApp, .pickMusic, .accessOff, .betaEnded,
    ]

    /// CLA-278: whether a held MENU goes back to the main menu now: setup is done, the main menu
    /// is at the bottom of the stack and does not show yet, and the top screen is not one of
    /// `holdStays`.
    public var holdsHome: Bool {
        setupDone && stack.count > 1 && stack.first?.screen == .main && !Self.holdStays.contains(top.screen)
    }
}

extension AppState {
    /// #809: whether the center key holds now (`ClickWheel.holdsCenter`): on the iPhone
    /// (`Features.libraryAdd`) with its library writer, on Now Playing, on Apple Music, with a
    /// song. Everywhere else the center is a button only, as before.
    public var centerHoldAdds: Bool {
        features.libraryAdd && hasLibraryWriter && top.screen == .now && service == .appleMusic && current != nil
    }
}
