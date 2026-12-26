import ActivityKit
import ClasifyCore
import ClasifyShell
import ClasifySkins
import Foundation
import UIKit

/// CLA-224: the lock screen card while a song is current: started when one is, updated when
/// the song, its place, play or pause, or the cover changes, or the time jumps (a seek), and
/// ended when no song is current or the Lock Screen setting is Off. The time runs by itself
/// on the card (the system's timer views), so a playing song needs no updates.
@MainActor
final class PhoneLockActivity {
    private var activity: Activity<LockActivityAttributes>?
    private var sent: LockCardContent?
    /// The cover's thumbnail, made once for each cover (memory only). CLA-354: from the large
    /// cover when the small one is not in memory.
    private var thumb = LockThumb()
    /// CLA-240 step B: the large cover written to the App Group for the card (`LockCoverFile`),
    /// by its cover ID, and a cover ID whose write failed, so it is not tried each tick.
    private var sharp: (coverID: String, name: String)?
    private var sharpFailed: String?
    private let coverFolder = LockCoverFile.folder()
    private var oldEnded = false
    /// What the last content was built from (`Built.same`).
    private var built: Built?
    /// iOS or the person ended the card: a new one starts only after a change.
    private var cleared = false
    /// After a refused start, the next try waits until then.
    private var retryAt = Date.distantPast
    /// CLA-312 (log only): the last tick, to see a suspended app, and whether the app was in front.
    private var lastTick: Date?
    private var wasActive = false
    /// CLA-312 (log only): reads what iOS delivers to the card (`contentUpdates`).
    private var watcher: Task<Void, Never>?
    /// CLA-312 (log only): the last press of a lock card key (`LockKeys.press`).
    private var lastPress: ContinuousClock.Instant?
    /// CLA-312: one new send on the front when the card is behind what was sent (`LockCardSync`).
    private var sync = LockCardSync()

    /// CLA-312 (log only): a lock card key was pressed, for the next update's start line.
    func pressed() { lastPress = .now }

    /// The ticker calls it every 250 ms.
    func update(from state: AppState, artwork: ArtworkLoader, now: Date = .now) {
        watch(state, now: now)
        if !oldEnded {
            // A card left from an earlier run of the app goes: this run starts its own.
            oldEnded = true
            for old in Activity<LockActivityAttributes>.activities {
                let id = old.id
                Task { await Self.end(id: id) }
            }
            if let coverFolder { LockCoverFile.clear(in: coverFolder) }  // and its cover file
        }
        // CLA-331: the last run's song shows paused in the app only; the card comes with the first Play.
        guard state.features.lockScreen, state.lockScreen, let ref = state.current, state.resumePick == nil else { return end() }
        // iOS ends a card after 8 hours, and the person can swipe it away. An ended card takes
        // no updates, so it goes; `sent` stays, and the next change (a song, play or pause, a
        // seek) starts a new card. Codex on #731.
        if let activity, activity.activityState == .ended || activity.activityState == .dismissed {
            self.activity = nil
            watcher?.cancel()  // CLA-312 log
            cleared = true
            sync = LockCardSync()  // CLA-312: an ended card is not sent again (Codex on #957)
        }
        // CTO on #731: the content looks the song up in its list (a scan of up to thousands of
        // songs), so it is built again only when the song, play or pause, the list or the
        // cover changed, or the time is more than 2 s from where it should be (a seek).
        let key = Built(ref: ref, playing: state.isPlaying, list: state.tracks(in: ref.playlist), t: state.t, at: now,
                        screen: state.cardLook)
        // With no card, the build runs again only to start one: after a change, or when a
        // refused start may try again (`retryAt`).
        // CLA-312: on the front, a card behind a dropped update is built and sent again, once.
        let resend = sync.takeResend()
        if !resend, let built, built.same(as: key), activity != nil || cleared || now < retryAt { return }
        guard var next = LockCardContent.now(in: state, at: now, cover: cover(in: state, artwork)) else {
            built = nil
            return end()
        }
        let file = sharpFile(in: state, artwork)
        next.coverFile = file.name
        // A song with no cover yet, or whose large cover still loads, is built again each tick,
        // so its cover shows when it comes.
        built = next.cover == nil || file.waits ? nil : key
        // `sent` is set only by a good start or update, so a refused start still tries again.
        if !resend, let sent, !LockCardContent.differs(sent, next, at: now) { return }
        let content = ActivityContent(state: next, staleDate: nil)
        let bytes = Self.bytes(next)
        if let activity {
            PlayLog.shared.add("lock card send: update, song \(Self.place(next)), \(bytes) bytes, "
                + "state \(Self.name(activity.activityState)), app \(Self.app())")
            logStart(old: sent, next, at: now, resend: resend)  // CLA-312 log
            sent = next
            let id = activity.id
            Task { await Self.update(id: id, content) }
            return
        }
        // No card yet: start one. Live Activities off, or a refused start (too many
        // activities), shows no card; it tries again 5 s later, so turning them on brings it.
        // The content changed since the ended card, so a new card may start: from here only
        // `retryAt` holds a refused start back (Codex on #731).
        cleared = false
        guard now >= retryAt else { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            retryAt = now.addingTimeInterval(5)
            return
        }
        do {
            activity = try Activity.request(attributes: LockActivityAttributes(), content: content)
            PlayLog.shared.add("lock card send: start, song \(Self.place(next)), \(bytes) bytes, state \(activity.map { Self.name($0.activityState) } ?? "none"), app \(Self.app())")
            watcher?.cancel()
            watcher = activity.map { Self.watch(id: $0.id) }
            sent = next
        } catch {
            retryAt = now.addingTimeInterval(5)
        }
    }

    private struct Built {
        let ref: TrackRef, playing: Bool, t: Double, at: Date
        /// CLA-310: the look of the card's screen. On Auto it changes only while the app is in front (`cardLook`).
        let screen: ScreenGlass
        /// The song's list. Kept, so its storage stays alive and a list that was read again
        /// (a new array, even with the same size) never looks the same (Codex on #731).
        let list: [Track]
        init(ref: TrackRef, playing: Bool, list: [Track], t: Double, at: Date, screen: ScreenGlass) {
            (self.ref, self.playing, self.list, self.t, self.at, self.screen) = (ref, playing, list, t, at, screen)
        }
        /// Nothing the card shows changed: the same list (the same storage, an O(1) check), and
        /// the time ran on as expected (within 2 s).
        func same(as new: Built) -> Bool {
            let expected = t + (playing ? new.at.timeIntervalSince(at) : 0)
            return ref == new.ref && playing == new.playing && screen == new.screen && Self.storage(list) == Self.storage(new.list)
                && list.count == new.list.count && abs(new.t - expected) <= 2
        }
        private static func storage(_ list: [Track]) -> UnsafeRawPointer? {
            list.withUnsafeBufferPointer { $0.baseAddress.map(UnsafeRawPointer.init) }
        }
    }

    private func end() {
        built = nil
        if sharp != nil || sharpFailed != nil, let coverFolder {
            LockCoverFile.clear(in: coverFolder)  // CLA-240 step B: no song, no cover file
        }
        sharp = nil
        sharpFailed = nil
        cleared = false
        sent = nil
        sync = LockCardSync()  // CLA-312: no card, nothing to send again
        guard let activity else { return }
        self.activity = nil
        watcher?.cancel()  // CLA-312 log
        let id = activity.id
        Task { await Self.end(id: id) }
    }

    // `Activity` is not Sendable, so the tasks get only its id (a String) and find the
    // activity again off the main actor. No main actor value crosses over.
    private nonisolated static func live(_ id: String) -> Activity<LockActivityAttributes>? {
        Activity<LockActivityAttributes>.activities.first { $0.id == id }
    }

    private nonisolated static func end(id: String) async {
        await live(id)?.end(nil, dismissalPolicy: .immediate)
    }

    private nonisolated static func update(id: String, _ content: ActivityContent<LockCardContent>) async {
        guard let activity = live(id) else {
            PlayLog.shared.add("lock card update: no activity")
            return
        }
        let start = ContinuousClock.now
        await activity.update(content)
        // CLA-312 (log only): when the update returned, and the content the card holds then.
        PlayLog.shared.add(LockCardLog.returned(ms: PlayLog.ms(since: start), song: place(activity.content.state),
                                                state: name(activity.activityState)))
    }

    /// CLA-312 (log only): one line for each content iOS delivers to the card, to see a dropped or
    /// late (out of order) update. It ends when the card ends or a new card replaces it.
    private nonisolated static func watch(id: String) -> Task<Void, Never> {
        Task.detached {
            guard let activity = live(id) else { return }
            for await content in activity.contentUpdates {
                PlayLog.shared.add("lock card took: song \(place(content.state)), state \(name(activity.activityState))")
                if Task.isCancelled { return }
            }
        }
    }

    // MARK: CLA-312 log (log only)

    /// The start line of an update: what changed, the last lock card press, and the background
    /// time iOS still gives the app ("max" in front).
    private func logStart(old: LockCardContent?, _ new: LockCardContent, at now: Date, resend: Bool) {
        let reason = resend ? "front resend" : old.map { old in
            LockCardLog.reason(
                song: old.title != new.title || old.artist != new.artist || old.album != new.album
                    || old.position != new.position || old.count != new.count || old.duration != new.duration,
                play: old.playing != new.playing, cover: old.cover != new.cover || old.coverFile != new.coverFile,
                look: old.screen != new.screen, time: abs(old.elapsed(at: now) - new.elapsed(at: now)) > 2)
        } ?? "first"
        PlayLog.shared.add(LockCardLog.start(reason: reason, pressMs: lastPress.map { PlayLog.ms(since: $0) },
                                             backgroundTime: LockCardLog.backgroundTime(UIApplication.shared.backgroundTimeRemaining)))
    }

    /// A late tick (the app was suspended), and the card's song against the app's when the app
    /// comes to the front. The song's place is built only then, not on each tick.
    private func watch(_ state: AppState, now: Date) {
        if let lastTick, now.timeIntervalSince(lastTick) > 2 {
            PlayLog.shared.add("ticker gap \(Int(now.timeIntervalSince(lastTick).rounded())) s")
        }
        lastTick = now
        let active = UIApplication.shared.applicationState == .active
        defer { wasActive = active }
        guard active, !wasActive else { return }
        let held = activity?.content.state
        sync.front(card: held, sent: sent, at: now)  // CLA-312
        let card = held.map(Self.place) ?? "none"
        let app = LockCardContent.now(in: state, at: now, cover: nil).map(Self.place) ?? "none"
        let behind = held.flatMap { held in sent.map { LockCardContent.differs(held, $0, at: now) } } ?? false
        PlayLog.shared.add("lock card on front: card \(card), app \(app)" + (behind ? ", card behind what was sent: send again" : ""))
    }

    /// The content's size as JSON, as near as the app can tell what ActivityKit sends.
    private nonisolated static func bytes(_ content: LockCardContent) -> Int {
        (try? JSONEncoder().encode(content))?.count ?? 0
    }

    private nonisolated static func place(_ content: LockCardContent) -> String {
        "\(content.position) of \(content.count)"
    }

    /// "active", "stale", "ended", "dismissed" (and any state a later iOS adds).
    private nonisolated static func name(_ state: ActivityState) -> String {
        String(describing: state)
    }

    private static func app() -> String {
        UIApplication.shared.applicationState == .active ? "active" : "background"
    }

    /// CLA-240 step B: the file of the playing song's large cover in the App Group, written once
    /// for each cover (Apple Music only: a Spotify cover never goes to disk). `waits`: the large
    /// cover is not loaded yet.
    private func sharpFile(in state: AppState, _ artwork: ArtworkLoader) -> (name: String?, waits: Bool) {
        guard state.service == .appleMusic, let coverFolder, let ref = state.current,
              let id = state.track(ref)?.largeCoverID
        else { return (nil, false) }
        if let sharp, sharp.coverID == id { return (sharp.name, false) }
        if sharpFailed == id { return (nil, false) }
        guard let image = artwork.image(for: id) else { return (nil, true) }
        guard let written = LockCoverFile.write(image, coverID: id, in: coverFolder) else {
            sharpFailed = id
            PlayLog.shared.add("lock cover file not written")
            return (nil, false)
        }
        sharp = (id, written.name)
        PlayLog.shared.add("lock cover file written (\(max(1, written.bytes / 1024)) KB)")
        return (written.name, false)
    }

    /// CLA-354: the small cover's thumbnail, or else the large cover's when only that one is in
    /// memory (`LockThumb`); the first one of a song is kept.
    private func cover(in state: AppState, _ artwork: ArtworkLoader) -> Data? {
        let id = LockCardContent.coverID(in: state)
        let large = state.current.flatMap { state.track($0)?.largeCoverID }
        let small = id.flatMap { artwork.image(for: $0) }
        // The large cover only when the small one is not in memory (it is the sharp file's, so it loads anyway).
        let got = thumb.take(id: id, small: small, large: small == nil ? large.flatMap { artwork.image(for: $0) } : nil,
                             smallLoading: id.map { artwork.isLoading($0) } ?? false, at: Self.clock)
        if let line = got.line { PlayLog.shared.add(line) }
        if let id, let image = got.encode { makeHEIC(id: id, from: image) }
        return got.data
    }

    /// CLA-359: the HEIC thumbnail is made off the main actor (about 250 ms). Meanwhile the card
    /// goes out with the JPEG, as before. `LockThumb.landed` takes the HEIC only while the same
    /// song's cover is kept, so an earlier song's HEIC never reaches a later song's card; then the
    /// content is built again and the card sent once more with the HEIC.
    private func makeHEIC(id: String, from image: CGImage) {
        let start = ContinuousClock.now
        let picture = Picture(image: image)
        Task.detached(priority: .utility) { [weak self] in
            let heic = LockCardContent.heicResult(of: picture.image)
            let ms = PlayLog.ms(since: start)
            await self?.heicLanded(id: id, heic, ms: ms)
        }
    }

    /// `CGImage` is immutable once made, and this task only reads it, so it may cross to the
    /// encode task (as `ArtworkLoader.Decoded` does).
    private struct Picture: @unchecked Sendable { let image: CGImage }

    private func heicLanded(id: String, _ heic: LockHEICResult, ms: Int) {
        let landed = thumb.landed(id: id, heic, ms: ms)
        PlayLog.shared.add(landed.line)
        if landed.changed { built = nil }  // the next tick builds the content with the HEIC and sends it
    }

    /// Seconds on a steady clock, for `LockThumb`'s 10 s line.
    private static var clock: Double { Double(PlayLog.ms(since: clockStart)) / 1000 }
    private static let clockStart = ContinuousClock.now
}
