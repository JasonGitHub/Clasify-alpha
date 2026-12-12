import ActivityKit
import ClasifyCore
import ClasifyShell
import ClasifySkins
import Foundation

/// CLA-224: the lock screen card while a song is current: started when one is, updated when
/// the song, its place, play or pause, or the cover changes, or the time jumps (a seek), and
/// ended when no song is current or the Lock Screen setting is Off. The time runs by itself
/// on the card (the system's timer views), so a playing song needs no updates.
@MainActor
final class PhoneLockActivity {
    private var activity: Activity<LockActivityAttributes>?
    private var sent: LockCardContent?
    /// The cover's thumbnail, made once for each cover (memory only).
    private var thumb: (coverID: String, data: Data)?
    private var oldEnded = false
    /// After a refused start, the next try waits until then.
    private var retryAt = Date.distantPast

    /// The ticker calls it every 250 ms.
    func update(from state: AppState, artwork: ArtworkLoader, now: Date = .now) {
        if !oldEnded {
            // A card left from an earlier run of the app goes: this run starts its own.
            oldEnded = true
            for old in Activity<LockActivityAttributes>.activities {
                let id = old.id
                Task { await Self.end(id: id) }
            }
        }
        guard state.features.lockScreen, state.lockScreen,
              let next = LockCardContent.now(in: state, at: now, cover: cover(in: state, artwork))
        else { return end() }
        // iOS ends a card after 8 hours, and the person can swipe it away. An ended card takes
        // no updates, so it goes; `sent` stays, and the next change (a song, play or pause, a
        // seek) starts a new card. Codex on #731.
        if let activity, activity.activityState == .ended || activity.activityState == .dismissed {
            self.activity = nil
        }
        // `sent` is set only by a good start or update, so a refused start still tries again.
        if let sent, !Self.differs(sent, next, at: now) { return }
        let content = ActivityContent(state: next, staleDate: nil)
        if let activity {
            sent = next
            let id = activity.id
            Task { await Self.update(id: id, content) }
            return
        }
        // No card yet: start one. Live Activities off, or a refused start (too many
        // activities), shows no card; it tries again 5 s later, so turning them on brings it.
        guard now >= retryAt, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        do {
            activity = try Activity.request(attributes: LockActivityAttributes(), content: content)
            sent = next
        } catch {
            retryAt = now.addingTimeInterval(5)
        }
    }

    private func end() {
        sent = nil
        guard let activity else { return }
        self.activity = nil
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
        await live(id)?.update(content)
    }

    /// The card shows something new, or its time is more than 2 s from the song's.
    static func differs(_ old: LockCardContent, _ new: LockCardContent, at now: Date) -> Bool {
        old.title != new.title || old.artist != new.artist || old.album != new.album
            || old.position != new.position || old.count != new.count || old.playing != new.playing
            || old.duration != new.duration || old.cover != new.cover
            || abs(old.elapsed(at: now) - new.elapsed(at: now)) > 2
    }

    private func cover(in state: AppState, _ artwork: ArtworkLoader) -> Data? {
        guard let id = LockCardContent.coverID(in: state) else { return nil }
        if let thumb, thumb.coverID == id { return thumb.data }
        guard let image = artwork.image(for: id), let data = LockCardContent.thumbnail(of: image) else { return nil }
        thumb = (id, data)
        return data
    }
}
