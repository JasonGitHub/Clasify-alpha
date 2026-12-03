import ClasifyCore
import Foundation
import LibrespotBridge
import os

/// Only the status and the URI go to the unified log, never a bridge message.
private let log = Logger(subsystem: AppID.bundle, category: "library")
/// How long each login and library step takes, in ms. Only the step name, the time and a
/// count go to the log: never a token, a username or a playlist name.
/// Read it with `log stream --predicate 'subsystem == "com.cappyai.mypod" && category == "timing"'`.
private let timing = Logger(subsystem: AppID.bundle, category: "timing")

/// Runs one step and logs its time.
@MainActor
private func timed<T: Sendable>(_ step: String, count: (T) -> Int? = { _ in nil }, _ body: () async throws -> T) async throws -> T {
    let start = ContinuousClock.now
    func ms() -> Int { Int((ContinuousClock.now - start) / .milliseconds(1)) }
    do {
        let value = try await body()
        if let n = count(value) {
            timing.notice("\(step, privacy: .public): \(ms(), privacy: .public) ms, \(n, privacy: .public) items")
        } else {
            timing.notice("\(step, privacy: .public): \(ms(), privacy: .public) ms")
        }
        return value
    } catch {
        timing.notice("\(step, privacy: .public): failed after \(ms(), privacy: .public) ms")
        throw error
    }
}

/// The user's Spotify library, read through librespot (not the Web API). It also owns
/// the login: the refresh token is in the Keychain, the access token only in memory.
///
/// Each read runs only when a screen or `prefetch` asks for it. The result stays in memory
/// for the session, and a second caller joins a read that still runs. Nothing goes to disk.
@MainActor
final class LibrespotLibrary: Library {
    private let client: LibrespotClient
    /// The canonical Spotify username, after a login. The Spotify-app player needs it
    /// for the Liked Songs context `spotify:user:<username>:collection`.
    private(set) var username: String?
    /// The reads of this session, done or running. A failed read leaves. `clearCache` empties
    /// both at each login and logout, so a read of another account is never used.
    private var playlistsRead: Task<[PlaylistSummary], any Error>?
    /// By playlist URI, or `Playlist.likedSongsID`.
    private var trackReads: [String: Task<[Track], any Error>] = [:]
    /// Bumped by every login and logout, so a read that started for an older session
    /// cannot fill the cache.
    private var session = 0
    /// The running `restoreSession`. Two refreshes with one refresh token can fail,
    /// because Spotify can replace the token, so callers share one.
    private var restoring: Task<Restore, Never>?
    /// Runs after each background login that worked, from a library read or from `SessionKeeper`.
    var restored: @MainActor () -> Void = {}
    /// Runs after each browser login that worked (CLA-60). The library is new, so nothing is stale.
    var loggedIn: @MainActor () -> Void = {}
    /// The newest bridge login (it may be done). Bridge logins run one at a time. Each event also
    /// carries its login id, so a late event of an older login is ignored.
    private var bridgeLogin: Task<Void, Never>?

    var onProgress: (@MainActor (_ playlist: String, _ done: Int, _ total: Int, _ albums: Int) -> Void)?

    /// CLA-195: an artist's screen shows its Popular songs from Spotify (on), or only its
    /// liked songs (off). The app reads the `artists.popular` switch once at launch.
    private let popularArtists: Bool

    init(client: LibrespotClient, popularArtists: Bool) {
        self.client = client
        self.popularArtists = popularArtists
    }

    var isLoggedIn: Bool { username != nil }

    /// Logs in through the browser: `.failed` when the user cancels or the login fails,
    /// `.notPremium` when the account is not Premium (CLA-66).
    func logIn(page: String?) async -> LoginResult {
        do {
            try await browserLogIn(page: page)
            loggedIn()
            return .ok
        } catch let error as BridgeError where error.status == LSB_ERR_NOT_PREMIUM {
            return .notPremium
        } catch {
            let status = (error as? BridgeError)?.status ?? 0
            log.error("login failed: status \(status, privacy: .public)")
            return .failed
        }
    }

    /// Throws when the user cancels, Spotify refuses, or the Keychain refuses the token.
    private func browserLogIn(page: String?) async throws {
        // A new browser login ends any older one ("Open browser again", card AX). The bridge
        // stops the older wait, but its tokens may already have come: it must not start a
        // session after this one began, or this login would fail its own check below.
        session += 1
        let mine = session
        let tokens = try await timed("oauth login") { try await LibrespotClient.oauthLogin(next: page) }
        // A logout or another login came while the browser was open. Do not undo it.
        guard session == mine else { throw BridgeError.cancelled }
        guard let refresh = tokens.refreshToken else { throw BridgeError.noRefreshToken }
        // `startSession` adds 1 to `session` before its first await, so this is its generation.
        let started = session + 1
        do {
            try await startSession(tokens.accessToken)
        } catch let error as BridgeError where error.status == LSB_ERR_NOT_PREMIUM {
            // Keep the login for "Check again" on the Premium screen (card AX, screen 135).
            // "Log out" there forgets it. If the Keychain refuses it, "Check again" would use
            // no token or an older account's token, so the login fails as on the Premium path.
            // A newer login or a logout came during the session start: save nothing, and
            // leave the session state to it.
            guard session == started else { throw BridgeError.cancelled }
            guard RefreshTokenStore.save(refresh) else {
                session += 1
                username = nil
                client.logout()
                throw BridgeError.keychain
            }
            throw error
        }
        // Keep the login only after it worked.
        guard RefreshTokenStore.save(refresh) else {
            session += 1
            username = nil
            client.logout()  // the UI shows the login screen, so no session may stay
            throw BridgeError.keychain
        }
    }

    /// Stops a login that waits for the browser. A login that already has its tokens
    /// stops too, because the user went back to the login screen.
    func cancelLogIn() async {
        session += 1
        username = nil
        clearCache()
        client.logout()  // a bridge login that already started must not leave a session
        await LibrespotClient.oauthCancel()
    }

    /// Logs in again with the refresh token in the Keychain. Returns false when there is
    /// no stored login, or the refresh or the login failed. The stored token stays, because
    /// the bridge cannot tell "offline" from "refused". Only `logOut` removes it.
    @discardableResult
    func restoreSession() async -> LoginResult {
        switch await reconnect() {
        case .done: .ok
        case .notPremium: .notPremium
        case .failed, .refused: .failed
        }
    }

    /// How a login with the stored refresh token ended. `.notPremium`: it worked, but the
    /// account is not Premium, so the session ended (CLA-66).
    enum Restore: Sendable { case done, failed, refused, notPremium }

    /// Logs in again with the stored refresh token, for example after the session dropped.
    /// The library stays when the account is the same. `.refused` means that Spotify rejected
    /// the token or no login is stored: only a new browser login helps. Callers share one run,
    /// because two refreshes with one refresh token can fail.
    func reconnect() async -> Restore {
        if let restoring { return await restoring.value }
        let task = Task {
            let result = await self.refreshAndStart()
            // Inside the task, so it runs once for each login, whichever caller started it.
            if result == .done { self.restored() }
            return result
        }
        restoring = task
        let result = await task.value
        if restoring == task { restoring = nil }
        return result
    }

    private func refreshAndStart() async -> Restore {
        guard let refresh = RefreshTokenStore.read() else { return .refused }
        let mine = session
        var started = -1
        do {
            let tokens = try await timed("oauth refresh") { try await LibrespotClient.oauthRefresh(refresh) }
            // A logout or a login came while the refresh ran. Do not save a token or
            // start a session, because that would undo it.
            guard session == mine else { return .failed }
            // Spotify can replace the refresh token, and then the old one stops working.
            // Keep the new one at once. If the Keychain refuses it, report no session,
            // so the app does not look logged in with a login that cannot come back.
            if let newRefresh = tokens.refreshToken, !RefreshTokenStore.save(newRefresh) { return .failed }
            // `startSession` adds 1 to `session` before its first await, so this is its generation.
            started = session + 1
            try await startSession(tokens.accessToken)
            return .done
        } catch let error as BridgeError where error.status == LSB_ERR_REFUSED {
            return .refused
        } catch let error as BridgeError where error.status == LSB_ERR_NOT_PREMIUM {
            // A logout or a newer login came first: this result is not for the session now.
            return session == started ? .notPremium : .failed
        } catch {
            return .failed
        }
    }

    /// Forgets the login: the Keychain item, the username and the cache. The access token
    /// is never kept: it goes straight to the bridge session.
    func logOut() {
        RefreshTokenStore.delete()
        client.logout()
        session += 1
        username = nil
        clearCache()
        // A restore that still runs sees the new session and stops. A later restore must not join it.
        restoring = nil
    }

    func playlists() async -> [Playlist]? {
        let list = await withSession("") { try await self.readPlaylists() }
        return list?.map { Playlist(id: $0.uri, name: $0.name, tracks: [], trackCount: $0.trackCount) }
    }

    func tracks(of playlist: String) async -> [Track]? {
        if Playlist.isArtistID(playlist) { return await artistSongs(playlist, liked: tracks(of: Playlist.likedSongsID)) }
        return await withSession(playlist) { try await self.readTracks(playlist) }
    }

    /// CLA-195: an artist's Popular songs (one read of the artist, cached in memory like any
    /// list), or its liked songs when the switch is off or that read fails or is empty.
    private func artistSongs(_ id: String, liked: [Track]?) async -> [Track]? {
        let popular = popularArtists ? await withSession(id) { try await self.readTracks(id) } : nil
        return SpotifyArtists.shown(id, popular: popular, liked: liked)
    }

    /// CLA-195: the artists of Liked Songs. It shares the Liked Songs read (cached, or the one
    /// that runs), so it reads nothing new from Spotify.
    func artists() async -> [Playlist]? {
        await tracks(of: Playlist.likedSongsID).map(SpotifyArtists.list)
    }

    /// Library sync fix D: the artists again, for an Artists screen with an old copy. A Liked
    /// Songs read younger than `likedFresh` is kept, and a running one is joined; else Liked
    /// Songs reads again, so an artist liked a moment ago in Spotify shows.
    func rereadArtists() async -> [Playlist]? {
        let fresh = likedReadAt.map { ContinuousClock.now - $0 < Self.likedFresh } ?? false
        if !fresh && likedReading == nil { trackReads[Playlist.likedSongsID] = nil }
        return await artists()
    }

    /// When the newest Liked Songs read ended well. A failed read keeps no time, and each
    /// login (`startSession`, also a restore after a drop) forgets it, so the next ask reads.
    private var likedReadAt: ContinuousClock.Instant?
    /// The running Liked Songs read, by a number that each new read takes.
    private var likedReading: Int?
    private var likedReads = 0
    /// The same 120 s as the reducer's `staleAfter`.
    private static let likedFresh = Duration.seconds(120)

    func rereadPlaylists() async -> [Playlist]? {
        playlistsRead = nil  // past the cached read; one that runs still delivers to its callers
        return await playlists()
    }

    func reread(_ playlist: String) async -> [Track]? {
        // CLA-195: read the artist's Popular songs and Liked Songs again.
        if Playlist.isArtistID(playlist) {
            trackReads[playlist] = nil
            return await artistSongs(playlist, liked: reread(Playlist.likedSongsID))
        }
        trackReads[playlist] = nil
        return await tracks(of: playlist)
    }

    func track(_ id: String) async -> Track? {
        let client = self.client
        return await withSession { try await client.track(uri: id) } ?? nil
    }

    /// Two reads at a time: Liked Songs and the playlist list. A screen that opens meanwhile
    /// joins the running read. CLA-194: their sizes go to `app_speed`; songs = Liked Songs only.
    func prefetch() async -> LibraryCount {
        async let liked = tracks(of: Playlist.likedSongsID)
        async let list = playlists()
        let (songs, lists) = await (liked, list)
        return LibraryCount(playlists: lists, songs: songs)
    }

    /// CLA-190: the bridge status of the newest failed read of each list ("" is the playlist
    /// list), for `use_error`. A number only, never the message. Memory only.
    private var failures: [String: Int32] = [:]

    func failureStatus(of key: String) -> Int? { failures[key].map { Int($0) } }

    /// Runs a read in the session. It logs in again once when the session dropped. `key` names
    /// the list for `failureStatus(of:)`; nil for a read that is not a list.
    private func withSession<T: Sendable>(_ key: String? = nil, _ read: () async throws -> T) async -> T? {
        if let key { failures[key] = nil }
        if !isLoggedIn, await restoreSession() != .ok { return nil }
        let mine = session
        do {
            return try await read()
        } catch let error as BridgeError where error == .cancelled {
            return nil  // The account changed while it read. The reducer drops this load.
        } catch let error as BridgeError where error.status == LSB_ERR_NOT_LOGGED_IN {
            // The account changed while it read. A restore now would log the old account in again.
            guard session == mine else { return nil }
            // The session dropped. Log in again once, then try once more.
            guard await restoreSession() == .ok else { return nil }
            do { return try await read() } catch {
                if let key, let error = error as? BridgeError { failures[key] = error.status }
                return nil
            }
        } catch {
            // Any other failure (a deleted playlist, a network error) would fail again after a
            // login, and a login empties the cache. The screen offers a retry.
            if let key, let error = error as? BridgeError { failures[key] = error.status }
            return nil
        }
    }

    private func readPlaylists() async throws -> [PlaylistSummary] {
        let mine = session
        let client = self.client
        let task = playlistsRead ?? Task { try await timed("rootlist", count: { $0.count }) { try await client.playlists() } }
        playlistsRead = task
        do {
            let list = try await task.value
            guard session == mine else { throw BridgeError.cancelled }  // the account changed meanwhile
            return list
        } catch {
            if playlistsRead == task { playlistsRead = nil }  // so that the next open reads again
            throw error
        }
    }

    /// A playlist that cannot be read (deleted, blocked in the region) fails, and its screen offers a retry.
    private func readTracks(_ id: String) async throws -> [Track] {
        let mine = session
        let client = self.client
        let uri = id == Playlist.likedSongsID ? nil : id
        let name = uri ?? "Liked Songs"
        // How far the read is, for the first library read's count (card AY, CLA-55).
        let report: @Sendable (Int, Int, Int) -> Void = { [weak self] done, total, albums in
            Task { @MainActor in self?.onProgress?(id, done, total, albums) }
        }
        let isNew = trackReads[id] == nil
        let task = trackReads[id] ?? Task<[Track], any Error> {
            do {
                // The time covers the context read and the metadata batches.
                return try await timed(uri == nil ? "liked songs read" : Album.isID(id) ? "album read" : Playlist.isArtistID(id) ? "artist read" : "playlist read", count: { $0.count }) {
                    try await client.tracks(playlistURI: uri, progress: report)
                }
            } catch let error as BridgeError {
                log.error("cannot read \(name, privacy: .public): status \(error.status, privacy: .public)")
                throw error
            }
        }
        trackReads[id] = task
        // Library sync fix D: the time of each Liked Songs read that ends well.
        var liked: Int?
        if isNew && id == Playlist.likedSongsID { likedReads += 1; liked = likedReads; likedReading = liked }
        do {
            let tracks = try await task.value
            if let liked, likedReading == liked { likedReading = nil }
            guard session == mine else { throw BridgeError.cancelled }
            if liked != nil { likedReadAt = .now }
            return tracks
        } catch {
            if let liked, likedReading == liked { likedReading = nil }
            if trackReads[id] == task { trackReads[id] = nil }
            throw error
        }
    }

    private func clearCache() {
        playlistsRead = nil
        trackReads = [:]
        likedReadAt = nil
        likedReading = nil
    }

    /// A login of the same account keeps the library and the username, so a reconnect
    /// is not seen above. Another account starts empty.
    private func startSession(_ token: String) async throws {
        session += 1
        let mine = session
        let previousName = username
        // Chain this login after the one before it, so the two never overlap.
        let (client, previous) = (self.client, bridgeLogin)
        let attempt = Task {
            await previous?.value
            // A cancel or logout while this login waited in line: do not start it.
            guard self.session == mine else { throw BridgeError.cancelled }
            return try await timed("bridge login") { try await client.login(accessToken: token) }
        }
        bridgeLogin = Task { _ = await attempt.result }
        let name = try await attempt.value
        guard session == mine else { throw BridgeError.cancelled }  // a logout or newer login came first
        if name != previousName { clearCache() }
        likedReadAt = nil  // library sync fix D: after a login or a restore, the artists read Liked Songs again
        username = name
    }
}
