import Foundation

/// Tech debt row 1 (12-26): moved unchanged from `State.swift`. Launch, setup, names, activation, pay and beta notices: the times and steps that the setup screens and the paid flow read.
extension AppState {
    /// Paid flow: the free count was filled because the server locked this paid Mac (a refund,
    /// or it was replaced), or because it signed out ("out." marks, CTO 12-08), so the pay
    /// screen says "Join myPod again to keep listening.".
    public var payRejoin: Bool { freeSongs.contains(where: isRejoinMark) }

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

    public var launchUse: LaunchUse {
        get { launchBox.value }
        set { launchBox.value = newValue }
    }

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

    /// Change 266: seconds from when the names came until the last of `names` has shown. 1 s
    /// for `songs` 20 or fewer, up to 2.5 s for 100 or more, and never longer than the time
    /// above for that many names. The time above while the count is not known.
    public static func namesTime(names: Int, songs: Int?) -> Double {
        guard names > 0 else { return 0 }
        return min(fullNamesTime(names), 1 + 1.5 * setupPace(songs: songs))
    }

    static func fullNamesTime(_ names: Int) -> Double { nameStart + nameGap * Double(names - 1) + nameFade }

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

    /// CLA-140: this Mac is not activated. CLA-156: the gate is always on, in every beta build.
    /// Paid flow: a launch build asks for no email; it counts free songs instead (`payGated`).
    var activateGated: Bool { !activated && features.activation && !launchBuild }  // CLA-202: never on the phone

    /// Paid flow (Jason 12-06): a signed build with `MyPodLaunch`. A beta build stays as it was.
    public var launchBuild: Bool { beta?.launch == true }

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
}
