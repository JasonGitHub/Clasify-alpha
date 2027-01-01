import Foundation

// Moved unchanged from `State.swift`. The small types that `AppState`'s fields use: pay and activation steps, now words, settings choices and looks.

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
/// `wheel` is shown as "Controls" since CLA-464; older comments call the group "Wheel".
public enum SettingsGroup: String, CaseIterable, Codable, Sendable {
    case music, screen, wheel
}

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

/// The screens' look: the Mac's Blue, White, or Dark (`AppState.screenLook`). The raw values also
/// go to the lock screen card, so they stay.
public enum ScreenGlass: String, CaseIterable, Codable, Sendable {
    case blue = "Blue", white = "White", dark = "Dark"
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
