// Moved unchanged from `State.swift`. The screens, the moves between them, a frame of the stack and the rows.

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
    /// CLA-406: one artist's albums on the iPhone, by the artist's ID: "All" (`Row.artistSongs`),
    /// then the albums (`AppState.artistAlbums`). A half screen, as `artists`. It never loads.
    case artistAlbums(artist: String)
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
    /// CLA-408: the iPhone's Body list (`BodyBuild`): a turn changes the whole device at once.
    case bodies
    /// CLA-408: the person's own build: Shell, Wheel Color, Wheel Text, Text Color.
    case customBody
    /// CLA-408: one color with three bars the wheel moves (`BodyColorBar`).
    case bodyColor(BodyColorPart)

    /// Screens that show a scrollable list the wheel moves through.
    public var isList: Bool {
        switch self {
        case .login, .auth, .loginFailed, .main, .playlists, .albums, .tracks, .settings, .confirm, .albumPanel, .color, .pickBody,
            .spotifyApp, .premium, .licenses, .pickMusic, .accessOff, .artists, .betaSoon, .betaEnded, .betaNew, .activate, .activation, .noSongs, .search,
            .settingsGroup, .artistAlbums, .bodies, .customBody:
            true
        case .about, .now, .coverFlow, .hello, .yourMusic, .loggedIn, .license, .pay, .nowLoading, .brightness, .bodyColor: false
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
    /// The Wheel Color screen's tenth color, "Custom" (CLA-449): the last one that was on the wheel
    /// (CLA-448), and whether the row stands on it. The wheel's color cannot say that: Custom starts
    /// with a ready color's code. Both go with the screen and are never saved.
    var customWheel: BodyColor?, onCustomWheel = false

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
    /// CLA-406: "All", the first row of `Screen.artistAlbums`: all songs of this artist. Its own
    /// case, so an album with the name "All" is never taken for it.
    case artistSongs(String)
    case shuffle, repeatMode, skin, deviceColor, clicker, menuBar, about, logOut
    /// CLA-224: the iPhone's "Lock Screen" row, after Clicker.
    case lockScreen
    /// CLA-272: the iPhone's "Audio Quality" row, after Lock Screen.
    case audioQuality
    /// The iPhone's "Dark Mode" row, the first row of Settings › Screen: Auto, On or Off (`DarkMode`).
    case darkMode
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
    /// CLA-408: the iPhone's "Body" row, right above Wheel. It opens `Screen.bodies`. The Mac's is `body`.
    case bodies
    /// One build in the Body list.
    case build(BodyBuild)
    /// The rows of `Screen.customBody`: Shell, Wheel Color, Wheel Text (Auto or Custom), Text Color.
    case customShell, customWheel, customTextMode, customText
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
