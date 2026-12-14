import ClasifyCore
import Foundation

/// CLA-318 (log only): one play log line when the audio quality mark first shows for the song
/// that is current, with how long after the song became current. No song names or IDs.
@MainActor final class PhoneBadgeLog {
    private var track: String?
    private var since = ContinuousClock.now
    private var shown = false

    /// The ticker calls it every 250 ms.
    func tick(_ state: AppState) {
        if state.current?.track != track {
            track = state.current?.track
            since = .now
            shown = false
        }
        guard !shown, track != nil, let badge = state.audioBadge else { return }
        shown = true
        PlayLog.shared.add("badge shown: \(badge), \(PlayLog.ms(since: since)) ms after the song became current")
    }
}
