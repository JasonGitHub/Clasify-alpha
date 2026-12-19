import Foundation

/// CLA-350: the activation helpers and `applyAccount` (the paid flow and the build notices),
/// moved out of Reducer.swift with no change.
extension ReducerRun {
    /// Card BW: one request to the activation server; its answer comes back as `.activation`.
    /// CLA-146: one check at a time. A check while one is on its way sends nothing; a press
    /// then takes that answer as its own, so no connection still shows 327.
    mutating func askActivation(_ effect: (Int) -> Effect, pressed: Bool, check: Bool = true) {
        if check && s.activateAsking(at: now) {
            if pressed { s.activatePressed = s.activateAsked }
            return  // a due timer check stays due until the answer comes
        }
        nextActivateCheck()
        s.activateRequest += 1
        if pressed { s.activatePressed = s.activateRequest }
        s.activateAsked = s.activateRequest; s.activateAskedAt = now
        fx.append(effect(s.activateRequest))
    }
    /// CLA-146: the next timer check, by `activateCheckDelay`; none after the 3 minutes.
    mutating func nextActivateCheck() {
        guard s.activateStopAt > 0 else { return }
        let elapsed = now - (s.activateStopAt - activateChecksFor)
        s.activateCheckAt = activateCheckDelay(elapsed: elapsed).map { now + $0 } ?? s.activateStopAt
    }
    mutating func startActivateChecks() { s.activateStopAt = now + activateChecksFor; nextActivateCheck() }
    /// Card BW: the page opens (320). The checks run for 3 minutes from now (CLA-146).
    mutating func openActivatePage() {
        pageIsOpen()
        s.activatePressed = s.activateRequest  // a page that cannot open shows 327
        fx.append(.openActivatePage(request: s.activateRequest))
    }
    /// 320: the browser shows the activate page, from "Open browser" or from the login (CLA-143).
    mutating func pageIsOpen() {
        s.activateRequest += 1; s.activateAsked = 0  // an answer to the flow before is dropped
        s.activateFlow += 1
        let step = s.activateStep
        if case .waiting(_, let mail) = s.activation { s.activateOpenMail = mail } else { s.activateOpenMail = 0 }
        startActivateChecks()
        showActivateStep(since: step)
    }
    /// The browser login with the current `authAttempt`. CLA-143: on a Mac that still has to
    /// activate, a Spotify login carries the activate page.
    mutating func logIn() {
        s.activateHandOver = false
        fx.append(s.activateGated && s.service == .spotify ? .logInActivating(token: s.authAttempt) : .logIn(token: s.authAttempt))
    }
    /// Card BW, 320 and 321: "Cancel" and MENU go back to 319 and stop the checks.
    mutating func cancelActivate() {
        let step = s.activateStep
        s.activateOpenMail = nil; s.activation = .locked; s.activateStopAt = 0
        showActivateStep(since: step)
        s.activateRequest += 1; s.activateAsked = 0  // an answer still on its way is dropped
        s.activateFlow += 1  // and a page URL still on its way
    }
    /// Card BW: the 1.5 s beat on 323, the timer checks, and their end after 3 minutes (322).
    mutating func activateTick() {
        if s.activatedAt > 0 {
            if now >= s.activatedAt + activateBeat { s.activatedAt = 0; setupNext() }
        } else if s.activateStopAt > 0 && now >= s.activateStopAt {
            let step = s.activateStep
            s.activateStopAt = 0
            showActivateStep(since: step)
        } else if s.activateStopAt > 0 && now >= s.activateCheckAt {
            askActivation(Effect.checkActivation, pressed: false)
        }
    }
    /// Card BW: a new Activate screen starts on its first row.
    mutating func showActivateStep(since before: ActivateStep) {
        if top.screen == .activate && s.activateStep != before { s.stack[s.stack.count - 1].sel = 0; s.stack[s.stack.count - 1].off = 0 }
    }
    /// The next setup step after the login: the Spotify app screen if Spotify needs the app and
    /// it is missing, else the first library read, else the main menu. Apple Music does not need it.
    mutating func setupNext() {
        if s.spotifyApp == false && s.service == .spotify { s.stack = [Frame(screen: .spotifyApp)]; return }
        // CLA-128: Activate comes before Your Music (CLA-156: always). CLA-140: also after
        // setup (a login after a lock), and by the remembered flag, so a "no connection" answer
        // does not hold an activated Mac.
        if s.activateGated {
            s.stack = [Frame(screen: .activate)]
            // CLA-143, card BY: the login page took the tab on to the email page, so 320, not 319.
            if s.activateHandOver { s.activateHandOver = false; pageIsOpen() }
            return
        }
        guard !s.setupDone else {
            s.stack = [Frame(screen: .main)]
            // CLA-140: a launch that showed Activate first restores the stored login only now.
            if !s.signedIn && !s.restoring { restore() }
            return
        }
        s.tok += 1
        s.stack = [Frame(screen: .yourMusic, loading: true, token: s.tok)]
        startFirstRun()  // the iPhone's first run "Fade in"; before the read, which can end at once
        fetch(.yourMusic)
        startFirstRunAllRead()  // after the first read: the playlist songs' covers for the first run
        // Card AY, change 141: the small screen fills with the playlist names meanwhile.
        if s.playlistsLoaded {
            s.namesAt = now
        } else if s.refreshing.insert(AppState.readKey(.playlists)).inserted {
            s.namesAt = 0
            fx.append(.refreshPlaylists)
        }
        firstRunPlaylists()  // covers flow: a list already in may end that part at once
    }
    /// `ask` false: the launch's restore, which must never show an access prompt (CLA-202: on a
    /// fresh iPhone, Apple's prompt came over Hello; it comes only after the Hello press).
    mutating func restore(ask: Bool = true) {
        s.authAttempt += 1; s.restoring = true
        fx.append(.restoreSession(token: s.authAttempt, ask: ask))
    }
    /// CLA-140: the launch check found that a remembered Mac is no longer active (turned off,
    /// moved out by a newer Mac, or a new mail flow). Playback stops and only Activate shows.
    mutating func lockToActivate(_ answer: Activation) {
        stop()
        // A restore still on its way is stale: its result must not replace Activate (Codex on
        // #325). After 323, setupNext() starts a new one.
        if s.restoring { s.restoring = false; s.authAttempt += 1 }
        if s.hint != nil { endHint(done: false) }
        s.beatUntil = 0; s.toast = ""; s.toastUntil = 0
        s.stack = [Frame(screen: .activate)]
        if case .waiting = answer { startActivateChecks() }  // 321, with its checks
    }
    /// The paid flow and the build notices, out of `applySession`: one function for all of them
    /// came near the 512 KB of a macOS test thread (CLA-187, CLA-306).
    @inline(never) mutating func applyAccount() {
        switch action {
        case .activation(let activation, let request, let failure):
            if let request, request == s.activateAsked { s.activateAsked = 0 }  // CLA-146: the next check may go
            guard request == nil || request == s.activateRequest else { return }  // an older request
            // Card BW: a timer check with no connection waits for the next one; a press shows 327.
            if activation == .offline && request != s.activatePressed { return }
            // Paid flow: a Mac that signed out is not joined until the server knows it.
            if s.signOutPending && activation.isActive { return }
            // CLA-140: the app remembers "activated". A launch answer that says this remembered
            // Mac is not active locks it: Activate shows over everything.
            let lock = request == nil && s.activated && s.setupDone && s.stack.first?.screen != .activate
            switch activation {
            case .active: s.activated = true
            case .locked, .waiting, .off: s.activated = false
            case .full, .mailBusy, .offline: break
            }
            let step = s.activateStep
            s.activation = activation
            s.activateFailure = activation == .offline ? failure : nil
            switch activation {
            case .waiting(_, let mail): if let open = s.activateOpenMail, mail > open { s.activateOpenMail = nil }  // a new mail: 321
            case .locked: break  // no mail yet: 320 stays
            case .active, .full, .off, .mailBusy, .offline: s.activateOpenMail = nil; s.activateStopAt = 0
            }
            if activation.isActive && top.screen == .activate {  // 323, then Your Music
                s.activatedAt = now
                if !fx.contains(.showWindow) { fx.append(.showWindow) }  // CLA-153: myPod comes back from the browser
            }
            showActivateStep(since: step)
            // Paid flow: a launch build has no Activate step. A locked paid Mac (a refund) has no
            // free songs left, so the pay screen comes at every song start.
            if lock && !s.activated {
                if s.launchBuild { lockToPay() } else { lockToActivate(activation) }
            }
            // Paid flow: the link joined this Mac. "It's yours." over the screen that shows; then
            // that screen again. During setup it joins with nothing new on the screen.
            if request != nil && request == s.payKeyAsked {
                if s.activated && s.setupDone && top.screen != .pay {
                    s.stack.append(Frame(screen: .pay))
                    s.payResume = nil; s.paySignIn = false; s.payOpenedAt = now; s.payTrack = nil
                }
            }
            if top.screen == .pay && s.activated && s.payStep != .joined {  // "It's yours."
                s.payStep = .joined; s.payJoinedAt = now
                if !fx.contains(.showWindow) { fx.append(.showWindow) }  // myPod comes back from the browser
            }

        case .signedOutOfMyPod(let ok):
            s.signOutInFlight = false
            if ok {  // the server is the truth again; a status asked before this answer may be stale
                s.signOutPending = false
                dropStatusAnswers()
            }
            // An Open myPod link that waited for it: the person asks to join this Mac, so the
            // key goes now, also after a failed call (the mark goes, as in `.openKey`).
            if let key = s.payKeyHeld {
                s.payKeyHeld = nil
                claimKey(key)
            }
            // A Join that waited for it: the join page opens now, or the error line shows.
            guard s.payJoinHeld != 0 else { return }
            let flow = s.payJoinHeld
            s.payJoinHeld = 0
            guard flow == s.payFlow, top.screen == .pay, s.payStep == .waiting else { return }
            if ok { fx.append(.openJoinPage(flow: flow, signIn: s.paySignIn)) } else { s.payStep = .failed }

        case .openKey(let key):
            // Only a launch build that is not joined. The person asks to join this Mac, so a
            // sign-out mark goes: the server answers for this Mac again.
            guard s.launchBuild, !s.activated else { return }
            // Codex on #609: a sign-out the server did not hear yet goes first, so it cannot
            // undo this join when it lands late. The key waits for its answer, in memory only.
            if s.signOutPending {
                s.payKeyHeld = key
                sendSignOut()
            } else {
                claimKey(key)
            }

        case .joinFailed(let flow):
            guard flow == s.payFlow, top.screen == .pay, s.payStep == .waiting else { return }
            s.payStep = .failed

        case .storeOwned(let owned):
            guard s.features.storePurchase else { return }
            if owned {
                storeUnlocked()
            } else if s.activated {
                // A refund (Apple revoked the purchase): locked, as a refunded joined Mac.
                s.activated = false
                if s.setupDone { lockToPay() }
            }

        case .purchaseEnded(let flow, let result):
            guard s.features.storePurchase else { return }
            // Owned counts also after a Cancel or MENU: the person paid.
            if result == .owned { return storeUnlocked() }
            guard flow == s.payFlow, top.screen == .pay, s.payStep == .waiting else { return }
            switch result {
            case .owned: break
            case .canceled: s.payStep = .join; s.payOpenedAt = now  // back to "Join myPod"
            case .pending: break  // Ask to Buy: the answer comes later as `.storeOwned`; Cancel goes back
            // Designer 2 (mock E4, E5): a failure shows its line with "Join myPod" selected.
            case .failed, .notFound: s.payStep = .failed; s.payNotFound = result == .notFound; top.sel = 0
            }

        case .loginCarriesActivate(let token):
            guard top.screen == .auth, top.token == token, s.activateGated else { return }  // a stale login
            s.activateHandOver = true

        case .checkActivation:
            // Paid flow: myPod came to the front. The person may have paid or signed in.
            if s.launchBuild && s.setupDone {
                if top.screen == .pay && s.payStep == .waiting { return askActivation(Effect.checkActivation, pressed: false) }
                return payAsk()
            }
            // CLA-146: also on 322, after the 3 minutes. It does not start the 3 minutes again.
            guard top.screen == .activate,
                  [.browserOpen, .checkMail, .stopped].contains(s.activateStep) else { return }
            askActivation(Effect.checkActivation, pressed: false)

        case .latestBeta(let build):
            // Every answer is saved ("never miss"); only one before the first key may show now.
            s.newBeta = max(build, s.newBeta ?? 0)
            // The number on a notice that shows never changes under the user.
            if !s.touched && !s.betaNoticedNow && build > (s.newBetaNow ?? 0) { s.newBetaNow = build }
            checkBeta()
        default: break
        }
    }
}
