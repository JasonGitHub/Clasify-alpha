/// Plan 3 (CLA-379): one place in the core that says which covers the screens draw now, so the
/// cover loader holds them (and, from PR 3, loads only them). PR 1 moves the loader's own rules
/// here with the same results: `ArtworkLoader.wantedCovers` (now `AppState.coversInUse`) and
/// `ArtworkLoader.heldMainCovers` (now `MainArtHold`).
extension AppState {
    /// The cover IDs of the playing track and of the track after it, on a half screen the
    /// covers that take turns there, and on Cover Flow the covers it draws, so none of them
    /// drops out of memory and blinks.
    /// `large`: the phone, which draws large covers (Now Playing, Cover Flow's middle).
    /// `now`: the skins' clock (`Date.timeIntervalSinceReferenceDate`), as the first run's times.
    public func coversInUse(large: Bool = false, now: Double) -> Set<String> {
        coversInUse(large: large, now: now, flowFrame: coverFlowHeldFrame)
    }

    /// `coversInUse` with Cover Flow's covers taken from `flowFrame` (nil: none).
    func coversInUse(large: Bool, now: Double, flowFrame: Frame?) -> Set<String> {
        var ids: Set<String> = []
        // The large covers too, which load in the background when the menu opens.
        if isHalf(top.screen) {
            // CLA-303: and the next set, so its covers are loaded and kept when it takes over.
            ids.formUnion((mainArt + nextArt).flatMap { [$0.coverID, $0.largeCoverID] }.compactMap { $0 })
        }
        // The cover that the main menu opens with, so MENU does not show the grey note square. The
        // rest of its set loads when the menu opens: the next cover shows `mainArtSlot` later.
        if let first = menuArt.first { ids.formUnion([first.coverID, first.largeCoverID].compactMap { $0 }) }
        // Cover Flow: the middle album and the 7 on each side that `CoverFlowStrip` draws, also
        // behind the song panel, and (plan 3 PR 3, the 153 loop) under Now Playing reached by the
        // cover's flight, where the strip stays built for the flight back (`coverFlowHeldFrame`).
        // During a drag, a coast or the thumb's follow: around where the strip shows (the glide
        // step of the cover ask test: one more cover on the far side than at rest).
        let flowPos = flowFrame != nil && flowFrame == coverFlowFrame ? coverFlowShownPos(at: now) : nil
        ids.formUnion(coverFlowCovers(large: large, at: flowFrame, pos: flowPos))  // CLA-202, CLA-235: playlists too
        ids.formUnion(innerCoversInUse(large: large, now: now))  // CLA-402: the album screen
        // The iPhone first run (PR C): the person's covers that ride in while "Music" is written.
        if firstRunFade, firstRun.holdsCovers(at: now) {
            ids.formUnion(firstRun.covers)
            ids.formUnion(firstRun.menuCovers ?? [])  // covers flow: kept until the main menu holds them
        }
        // Pay screen 2b: the cover of the song that waits.
        if top.screen == .pay, let id = payTrack?.coverID { ids.insert(id) }
        guard let ref = current else { return ids }
        if let id = track(ref)?.coverID { ids.insert(id) }
        // Now Playing draws the large cover there (`CoverSize.ids`).
        if large, let id = track(ref)?.largeCoverID { ids.insert(id) }
        let list = tracks(in: ref.playlist)
        if let index = list.firstIndex(where: { $0.id == ref.track }), index + 1 < list.count,
           let next = list[index + 1].coverID {
            ids.insert(next)
        }
        return ids
    }
}

extension AppState {
    /// CLA-402 (walk log of the first build: "asks with no load: 22 (cover flow album 22; top
    /// main (half))"): the album screen (a phone on its side, the Duo's inner display) draws its
    /// strip over the main menu, so its covers were in no use above and no load started for them:
    /// the middle cover stayed the small copy, and the background and the page waited for it.
    /// Its covers now: the small covers of the albums the strip can draw (`innerSeen` on each side
    /// of where it shows), and with `large` (the phone) the large covers of the middle album and
    /// `coverFlowLargeNear` on each side, as Cover Flow (the large cache holds 5). Empty unless
    /// the albums show.
    public func innerCoversInUse(large: Bool, now: Double) -> Set<String> {
        guard innerLook == .albums else { return [] }
        let list = coverFlowAlbums
        guard !list.isEmpty else { return [] }
        let last = list.count - 1, place = min(max(innerPlace(at: now), 0), Double(last))
        let down = Int(place.rounded(.down)), up = Int(place.rounded(.up))
        let small = albumCovers, big = albumLargeCovers
        var ids = Set(list[max(0, down - Self.innerSeen)...min(last, up + Self.innerSeen)].compactMap { small[$0.id] })
        if large {
            let mid = Int(place.rounded()), near = Self.coverFlowLargeNear
            ids.formUnion(list[max(0, mid - near)...min(last, mid + near)].compactMap { big[$0.id] })
        }
        return ids
    }

    /// The most places on each side of the middle that the album screen's strip draws
    /// (`InnerMeasures.seen`: 6 on the Duo, 8 on a phone on its side).
    public static let innerSeen = Int(max(InnerMeasures.duo.seen, InnerMeasures.side.seen))

    /// Plan 3 PR 3: Cover Flow's frame while its covers are drawn: Cover Flow and its song panel
    /// (`coverFlowFrame`), and Now Playing reached by the cover's flight (`nowOverCovers`,
    /// `nowOverPanel`), which keeps `PocketCoverFlow` as the screen, the strip built under it for
    /// the flight back. Nil on other screens.
    public var coverFlowHeldFrame: Frame? {
        if let frame = coverFlowFrame { return frame }
        guard nowOverCovers || nowOverPanel else { return nil }
        return stack.last { $0.screen == .coverFlow }
    }

    /// Plan 3 PR 3 (Codex on #1130): the covers held only for the flight back: Cover Flow's under
    /// Now Playing reached by the flight that no other use holds (not the playing or the next
    /// song's, Codex again). They stay in memory, but no new load starts for them there (the strip
    /// is hidden, its load line is closed); Cover Flow loads them through its line when it shows
    /// again. Empty on other screens.
    public func coversHeldForTheFlightBack(large: Bool, now: Double) -> Set<String> {
        guard coverFlowFrame == nil, let frame = coverFlowHeldFrame else { return [] }
        return coverFlowCovers(large: large, at: frame).subtracting(coversInUse(large: large, now: now, flowFrame: nil))
    }
}

/// The covers that the half-screen panel (main menu, Playlists) still shows or fades from, as
/// `MainArtPanel` does: it switches to a new set once one of its covers is loaded, then fades
/// over 1 s. Moved from `ArtworkLoader.heldMainCovers` (plan 3 PR 1), same rules. Times are
/// seconds on one steady clock (the loader passes `CACurrentMediaTime()`).
public struct MainArtHold: Sendable {
    /// After the main menu closed: its covers stay while the next screen slides in (0.22 s on
    /// the Mac, 0.28 s on the phone), with a margin.
    public static let leaveHold = 0.5
    /// The panel's 1 s fade from the old set, with a margin.
    public static let fadeHold = 2.0

    private var shown: Set<String> = []
    /// The first cover IDs of `shown` (`MainArt.firstCoverID`: the default covers, or the large
    /// ones with `large`). The panel decides when to switch sets from these only, so this must too.
    private var shownDefaults: Set<String> = []
    /// The set before `shown`, kept while the panel fades from it, until `fadeEnds`.
    private var fading: Set<String> = []
    private var fadeEnds = -Double.infinity
    /// When the main menu closed.
    private var leftAt: Double?

    public init() {}

    /// The covers to hold for the panel now. `loaded`: the cover is in memory.
    public mutating func held(in state: AppState, large: Bool, now: Double, loaded: (String) -> Bool) -> Set<String> {
        guard state.isHalf(state.top.screen) else {
            let left = leftAt ?? now
            leftAt = left
            // The old set only while its fade still runs.
            if now - left < Self.leaveHold {
                return now < fadeEnds ? shown.union(fading) : shown
            }
            shown = []
            shownDefaults = []
            fading = []
            return []
        }
        leftAt = nil
        // As `MainArtPanel.switches`: a first cover of the new set is loaded, or none of the old.
        let defaults = Set(state.mainArt.compactMap { large ? $0.largeCoverID ?? $0.coverID : $0.coverID })
        let ids = defaults.union(state.mainArt.compactMap(\.largeCoverID))
        if ids != shown && (defaults.contains(where: loaded) || !shownDefaults.contains(where: loaded)) {
            fading = shown
            shown = ids
            shownDefaults = defaults
            fadeEnds = now + Self.fadeHold
        }
        return now < fadeEnds ? shown.union(fading) : shown
    }
}

/// Plan 3 PR 3 (Rule 1): the phone's cover loader loads only covers in use. A screen that
/// leaves still draws for its slide or its doors (0.28 s on the phone), and Cover Flow's strip
/// for the doors' close, so a cover stays held for `leaveHold` after it leaves `coversInUse`.
/// Times are seconds on one steady clock (the loader passes `CACurrentMediaTime()`).
public struct CoverLeaveHold: Sendable {
    /// The phone's screen slide and Cover Flow's doors (0.28 s), with a margin.
    public static let leaveHold = 0.5

    private var held: Set<String> = []
    /// When each held cover left the covers in use.
    private var leftAt: [String: Double] = [:]

    public init() {}

    /// The covers to hold now: `inUse`, and those that left it less than `leaveHold` ago.
    public mutating func held(inUse: Set<String>, now: Double) -> Set<String> {
        for id in held where !inUse.contains(id) && leftAt[id] == nil { leftAt[id] = now }
        for id in inUse { leftAt[id] = nil }
        leftAt = leftAt.filter { now - $0.value < Self.leaveHold }
        held = inUse.union(leftAt.keys)
        return held
    }
}
