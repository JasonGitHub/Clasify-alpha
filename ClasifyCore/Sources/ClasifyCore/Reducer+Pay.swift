import Foundation

/// CLA-350: the pay screen and myPod account helpers,
/// moved out of Reducer.swift with no change.
extension ReducerRun {
    /// Paid flow, screen B: the free songs are used up (or a paid Mac locked at launch).
    /// Playback stops and only the pay screen shows, as on Activate.
    /// Spec D: it opens over the screen that shows (an empty Now Playing closes first), so
    /// MENU goes back there and browsing stays free. `resume` plays after "It's yours.".
    mutating func payWall(resume: TrackRef?) {
        // Pay screen 2b (Jason 02:06 JST 12-08): the song shows on the screen; a copy, so a list
        // that loads again later does not change it. No song: the box.
        s.payTrack = resume.flatMap { s.track($0) }
        stop()
        if s.hint != nil { endHint(done: false) }
        s.toast = ""; s.toastUntil = 0
        if top.screen == .now && s.stack.count > 1 { s.stack.removeLast(); s.nowMode = .volume; s.overlayUntil = 0 }
        // CTO on #621: "A new version is out" stays on top, so "Get New Version" still works;
        // the pay screen waits under it and shows when the notice closes.
        if !s.stack.contains(where: { $0.screen == .pay }) {
            if top.screen == .betaNew { s.stack.insert(Frame(screen: .pay), at: s.stack.count - 1) } else { s.stack.append(Frame(screen: .pay)) }
        }
        s.payStep = .join; s.payResume = resume; s.payOpenedAt = now; s.paySignIn = false
        payAsk()  // the person may have paid in the browser after a Cancel
    }
    /// Paid flow: one status check, while this launch build is not joined. An `active` answer
    /// on the pay screen shows "It's yours."; elsewhere it only ends the song count.
    mutating func payAsk() {
        guard s.launchBuild, !s.activated, !s.signOutPending, now - s.activateAskedAt >= payAskGap else { return }
        askActivation(Effect.checkActivation, pressed: false)
    }
    /// Spec D: "Join myPod" opens the join page; the screen waits in place and checks.
    mutating func startJoin() {
        s.payFlow += 1
        s.payStep = .waiting; s.payWaitAt = now; s.payCheckAt = now + (payCheckDelay(elapsed: 0) ?? 0)
        // The Mac App Store version: Apple's purchase sheet, or the Restore line (row 1).
        if s.features.storePurchase {
            s.payNotFound = false
            fx.append(top.sel == AppState.payRestoreRow ? .restoreApp(flow: s.payFlow) : .buyApp(flow: s.payFlow))
            return
        }
        // Codex on #608: a sign-out the server did not hear yet goes first; the join page opens
        // after its answer (`.signedOutOfMyPod`), so a late sign-out cannot undo the join.
        if s.signOutPending {
            s.payJoinHeld = s.payFlow
            sendSignOut()
        } else {
            fx.append(.openJoinPage(flow: s.payFlow, signIn: s.paySignIn))
        }
    }
    /// Spec D: Cancel (center, click or MENU) goes back to "Join myPod" and stops the checks.
    mutating func cancelJoin() {
        s.payFlow += 1  // a page URL still on its way opens nothing
        s.payStep = .join; s.payOpenedAt = now
        // Codex on #604: a check still on its way stays the one check; its answer still counts
        // ("It's yours." on an `active`). Else the person may have paid just before the Cancel.
        payAsk()
    }
    /// MENU on the pay screen: back to the screen under it. The next song start asks again.
    mutating func closePay(restartRead: Bool = true) {
        s.stack.removeLast()
        s.payStep = .join; s.payResume = nil; s.paySignIn = false; s.payTrack = nil
        s.payFlow += 1  // Codex on #599: a join page URL still on its way opens nothing
        // Codex on #599: no start waits on a read under the pay screen (a list or Cover Flow):
        // the person closed it. A list read that ended under it was dropped, so it starts again.
        s.startToken = nil; s.shuffleToken = nil; s.startOnCovers = false
        if restartRead && top.loading {
            s.tok += 1; top.token = s.tok
            fetch(top.screen)
        }
        payAsk()
    }
    /// The pay screen's timer: the next status check, or the end of "It's yours.".
    mutating func payTick() {
        if s.payStep == .joined {
            guard now >= s.payJoinedAt + payJoinedBeat else { return }
            guard let resume = s.payResume else {
                // Sign in from Settings: the song that plays (or waits) shows, as after a pick.
                let signIn = s.paySignIn
                closePay()
                if signIn && s.current != nil { s.stack.append(Frame(screen: .now)) }
                return
            }
            // Codex on #599: Now Playing would cover a list still loading under the pay screen,
            // and its read would be dropped again. That list goes; MENU opens it again.
            closePay(restartRead: false)
            if top.loading && s.stack.count > 1 { s.stack.removeLast() }
            play(resume.playlist, resume.track)
        } else if s.payStep == .waiting && !s.features.storePurchase && now >= s.payCheckAt {  // the store: no server
            // The wait ends after `payWaitFor`: the page and the link are old, so Join starts over.
            guard let delay = payCheckDelay(elapsed: now - s.payWaitAt) else { return cancelJoin() }
            s.payCheckAt = min(now + delay, s.payWaitAt + payWaitFor)
            askActivation(Effect.checkActivation, pressed: false)
        }
    }
    /// The Mac App Store version: the unlock is owned. "It's yours." on the pay screen, as after a join.
    mutating func storeUnlocked() {
        s.activated = true
        if top.screen == .pay && s.payStep != .joined { s.payStep = .joined; s.payJoinedAt = now }
    }
    /// Paid flow: a paid Mac that the launch check finds locked (a refund). Its free count is
    /// filled, so no song plays free; a song that plays stops at the pay screen.
    mutating func lockToPay() {
        let fill = (s.freeSongs.count..<max(freeSongLimit, s.freeSongs.count)).map { "locked.\($0)" }
        // Codex on #608: a Mac that used its free songs before it paid gets one mark too, so its
        // pay screen asks it to join again (`payRejoin`).
        s.freeSongs += fill.isEmpty && !s.payRejoin ? ["locked.\(s.freeSongs.count)"] : fill
        if let ref = s.current { payWall(resume: ref) }
    }
    /// Paid flow: the use since the last report goes into the free time (at most
    /// `windowGapLimit`, as a sleep or a stuck report counts no more); the next part starts now.
    mutating func settleFreeTime() {
        if let at = s.freeShownAt, now > at {
            s.freeSeconds = min(s.freeSeconds + min(now - at, windowGapLimit), freeTimeLimit)
        }
        s.freeShownAt = s.freeTimeCounts ? now : nil
    }
    /// Paid flow (Jason 23:50 JST 12-07): MENU, or Cancel of a Sign in, on the pay screen. A
    /// locked Mac stays on it (back to "Join myPod"); else it closes, as built.
    mutating func leavePay() {
        guard s.payGated else { return closePay() }
        s.paySignIn = false
        if s.payStep == .waiting { cancelJoin() } else { payAsk() }  // the person may have paid in the browser
    }
    /// Paid flow: "Sign in" in Settings. The pay screen opens in its wait at once and the join
    /// page opens; the song does not stop. Cancel or MENU goes back to Settings.
    mutating func signInFromSettings() {
        s.stack.append(Frame(screen: .pay))
        s.payResume = nil; s.payOpenedAt = now; s.payTrack = nil
        s.paySignIn = true  // before `startJoin`: the page opens at its Sign in step
        startJoin()
    }
    /// Paid flow: "Sign out" (Jason 16:26 JST 12-07): out of myPod and of the music service.
    /// The free count is full, so the next song start shows the pay screen. The server hears
    /// it through `/v1/signout`; until it answers, the mark keeps this Mac not joined.
    mutating func signOutOfMyPod() {
        s.activated = false; s.signOutPending = true
        let fill = (s.freeSongs.count..<max(freeSongLimit, s.freeSongs.count)).map { "out.\($0)" }
        // CTO 12-08: a Mac that used its free songs before it joined gets one mark too, so its
        // pay screen asks it to join again (`payRejoin`), as in `lockToPay`.
        s.freeSongs += fill.isEmpty && !s.payRejoin ? ["out.\(s.freeSongs.count)"] : fill
        sendSignOut()
        logOut()
    }
    /// Paid flow: the `mypod://open` key goes to the server (`/v1/key`).
    mutating func claimKey(_ key: String) {
        s.signOutPending = false
        askActivation({ .claimKey(key: key, request: $0) }, pressed: false, check: false)
        s.payKeyAsked = s.activateRequest
    }
    /// Paid flow: one `/v1/signout` call at a time, so no second answer comes after a join
    /// that waited for the first (Codex on #609).
    mutating func sendSignOut() {
        guard !s.signOutInFlight else { return }
        s.signOutInFlight = true
        dropStatusAnswers()  // Codex on #608: a status asked before it (also the launch check) cannot undo it
        fx.append(.signOutOfMyPod)
    }
    /// Paid flow: a status answer to any request asked until now is dropped.
    mutating func dropStatusAnswers() {
        s.activateRequest += 1; s.activateAsked = 0
    }
}
