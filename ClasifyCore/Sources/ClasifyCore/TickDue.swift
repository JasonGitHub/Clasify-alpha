extension AppState {
    /// CLA-205: the app sends `.daySend` when this is true: at its start, then every
    /// `daySendEvery`. In the core, so the timer's rule has tests; the app only asks it.
    public func daySendDue(at now: Double) -> Bool { daySendAt == 0 || now >= daySendAt }

    /// The reducer's toast, overlay, scroll bar, cover and Cover Flow letter timers run on
    /// `.tick`. Each `.tick` redraws the skin, so the app's timer loop sends it only when this is
    /// true: a timer has run out. CLA-202: in the core, so the Mac and the iPhone shells share it.
    public func tickDue(at now: Double) -> Bool {
        let toastDone = toastUntil > 0 && now > toastUntil
        let overlayDone = overlayUntil > 0 && now > overlayUntil
        let scrollDone = scrollUntil > 0 && now > scrollUntil
        let artDone = (artUntil > 0 && now > artUntil) || (artLoopUntil > 0 && now > artLoopUntil)  // CLA-303
            || (artHeld && isHalf(top.screen) && now > artFadeUntil)  // CLA-434
        let letterDone = letterUntil > 0 && now > letterUntil
        // "You’re in" (card AX, change 175) goes on after its beat.
        let beatDone = beatUntil > 0 && now >= beatUntil
        // The first read waits until every playlist name has shown (card AY, change 191).
        let namesDone = namesHold > 0 && now >= namesHold
        // A first-time hint's tip shows, or the hint ends (card BA, BA.1).
        let hintDone = hintDue > 0 && now >= hintDue
        // A beta's warning on day 27, or its end on day 30 (card BI v2).
        let betaDone = betaDue > 0 && now >= betaDue
        // Card BW, CLA-146: the Activate screen's timer checks, their 3-minute end, and the 1.5 s beat.
        let activateDone = activateDue(at: now) || payDue(at: now)  // paid flow: the pay screen's checks
        // CLA-170: a song's read with no answer in 3 s; Now Playing shows the service name.
        let readDone = readOverdue(at: now)
        // CLA-183: library data arrived while Search is open; its index is made again.
        let searchDone = searchIndexDue(at: now)
        // CLA-186: a play press brought no music in 20 s, for `first_step`.
        let firstStepDone = firstStepDue(at: now)
        // Paid flow: the free time ends, or a locked Mac shows another screen than the pay screen.
        // Codex on #621: a Mac that joined under the new-version notice shows "It's yours.".
        let lockDone = freeTimeDue(at: now) || payLockDue || (top.screen == .pay && activated && payStep != .joined)
        // CLA-247: a Cover Flow open waits for the playlist list (and the All list) no longer than its limit.
        let holdDone = coverFlowHoldEnd.map { now >= $0 } ?? false  // CLA-335: 3 s for the All list
        // The iPhone's idle jump to Now Playing.
        let idleDone = idleNowDue(at: now)
        // CLA-226: with hold on the screen goes dark, or lights when it may no longer stay dark.
        let darkDone = darkDue(at: now) || litDue(at: now)
        // CLA-338: an early Play waited its longest for the last run's song.
        let resumeDone = resumePlayDue(at: now)
        // CLA-370: the thumb's follow came to rest, or its lift's glide ended.
        let followDone = wheelFollowDue(at: now)
        // CLA-365: a network change held 3 s, or a list loaded 10 s.
        let offlineDone = offlineDue(at: now)
        // #1259: the open album's songs read ran 10 s: its known songs show.
        let songsLong = innerSongsLongDue(at: now)
        // #1259 way B: the album in the middle rested: its songs read early.
        let earlyRead = innerEarlyReadDue(at: now)
        // The iPhone first run's exit.
        let firstRunDone = firstRunDue(at: now)
        return firstRunDone || offlineDone || songsLong || earlyRead || followDone || resumeDone || idleDone || darkDone || holdDone || toastDone || overlayDone || scrollDone || artDone || letterDone || beatDone || namesDone || hintDone
            || betaDone || activateDone || readDone || searchDone || firstStepDone || lockDone
    }
}
