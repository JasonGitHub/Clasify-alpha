/// Tech debt review (CTO 01:48 JST 12-16, way A, step 1): what the apps' 250 ms loop does on each
/// beat, in the core so its rules have tests. Each app keeps only the sleep, the device calls
/// and the sends; it does the steps in the order given, so no step is lost or reordered.
/// Not used by the apps yet (step 2 wires them).
public enum BeatStep: Equatable, Sendable {
    /// Send this action to the store.
    case send(Action)
    /// Mac: start (true) or reset (false) the Spotify player's pre-warm. Only Spotify needs it:
    /// it starts the hidden Spotify app.
    case spotifyWarm(Bool)
    /// Mac: look for the Spotify desktop app and send `.spotifyAppFound` with the answer.
    case lookForSpotifyApp
    /// Mac: bring the device window to the front.
    case raiseWindow
    /// `ArtworkLoader.prefetchNext(in:)`.
    case prefetchCovers
    /// iPhone: keep the main menu's cover addresses (`PhoneCovers.update`).
    case rememberCovers
    /// iPhone: update the lock screen card.
    case updateLockCard
    /// iPhone, CLA-226: the real brightness follows the dark state.
    case backlight(dark: Bool)
    /// iPhone, CLA-226/317: the idle timer is off while this is true (one log line per change,
    /// written by the app).
    case keepAwake(Bool)
    /// iPhone, CLA-226: the battery line (every 5 minutes).
    case batteryLog
    /// iPhone, CLA-318: the quality mark line, from the state read at the top of the beat (today's
    /// `badgeLog.tick(state)` reads that copy, not the state after the sends).
    case badgeLog
}

public struct Beat: Sendable {
    /// The loop's beat.
    public static let every = Duration.milliseconds(250)
    /// While the Spotify App screen shows, the Mac looks for the app this often, quietly (change 174).
    public static let spotifyLookEvery = 3.0

    /// The edges: the Spotify sign-in last beat, the last look for the app, a raise last beat.
    var spotifySignedIn = false
    var spotifyLookAt = 0.0
    var raised = false

    public init() {}

    /// The Mac's beat, from one look at the state. Today's order: pre-warm edge, cover
    /// prefetch, the Spotify app look, `.tick`, `.daySend`, the window raise.
    public mutating func mac(_ s: AppState, now: Double) -> [BeatStep] {
        var steps: [BeatStep] = []
        // Only Spotify needs the pre-warm. The store app has no Spotify, so no pre-warm.
        let spotify = s.features.services.contains(.spotify) && s.signedIn && s.service == .spotify
        if spotify != spotifySignedIn { steps.append(.spotifyWarm(spotify)) }
        spotifySignedIn = spotify
        steps.append(.prefetchCovers)
        if s.top.screen == .spotifyApp, now - spotifyLookAt >= Self.spotifyLookEvery {
            spotifyLookAt = now
            steps.append(.lookForSpotifyApp)
        }
        if s.tickDue(at: now) { steps.append(.send(.tick)) }  // CLA-202: the timer rules are in the core
        if s.daySendDue(at: now) { steps.append(.send(.daySend)) }  // CLA-205
        // When the browser login works (change 170) or the Spotify app is found (174), myPod
        // comes to the front, once. Not for "You’re all set": the library read may take long,
        // and the person may work elsewhere. CLA-153: not when the login took the tab on to
        // the activate page.
        let raises = s.beatUntil > 0 && s.top.screen != .yourMusic && !s.browserLeads
        if raises && !raised { steps.append(.raiseWindow) }
        raised = raises
        return steps
    }

    /// The iPhone's beat from the state read at the top of the beat. Today's order: cover prefetch,
    /// remembered covers, the lock card, `.touchDown` for a finger held still, `.tick`, then the
    /// quality mark line: it reads this same copy and comes after the sends, as today (it only
    /// reads the state and its own clock, so its place among the later steps does not change its
    /// line). No `.daySend`: the phone has no analytics.
    public func phone(_ s: AppState, now: Double, fingerDown: Bool) -> [BeatStep] {
        var steps: [BeatStep] = [.prefetchCovers, .rememberCovers, .updateLockCard]
        // CLA-226: a finger held still is a touch too: the 20 s to dark start again.
        if fingerDown, s.keepScreenOn, !s.backlightDark { steps.append(.send(.touchDown)) }
        if s.tickDue(at: now) { steps.append(.send(.tick)) }
        steps.append(.badgeLog)
        return steps
    }

    /// The iPhone's beat after its sends, from the state they made: the brightness, the idle
    /// timer, then the battery line. `now` is read again after the sends, as today.
    public func phoneAfterSends(_ s: AppState, now: Double) -> [BeatStep] {
        [.backlight(dark: s.backlightDark), .keepAwake(s.keepAwake(at: now)), .batteryLog]
    }
}
