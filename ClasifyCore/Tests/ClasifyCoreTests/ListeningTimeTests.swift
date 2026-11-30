import Foundation
import Testing
@testable import ClasifyCore

/// Requirement 5 (Jason's brief, 11-30): 10 minutes of music give about 10 minutes in
/// `day_active`, for each way a player reports its place. The core sees only `.position` and
/// `.trackChanged`: Spotify reports every 1 s a place made from the wall clock (`tick`); Apple
/// Music and own files report every 0.5 s the real playhead. A hidden window can slow the
/// reports (App Nap): here every 10 s.
extension DayActiveTests {
    func dayActive(_ sent: [BetaEvent]) -> [DayUse] {
        sent.compactMap { if case .dayActive(let d, _, _, _) = $0 { d } else { nil } }
    }

    /// Plays `minutes` of songs `songLength` long, with a report every `step` seconds, then
    /// quits, and gives the `day_active` minutes and songs.
    func listen(minutes: Double = 10, step: Double, songLength: Double = 240) -> (minutes: Double, songs: Int) {
        var s = playing()
        var sent: [BetaEvent] = []
        let start = at(10), total = minutes * 60
        var t = 0.0, song = 0
        while t <= total {
            let n = Int(t / songLength)
            if n != song {
                song = n
                sent += events(&s, .trackChanged("l\(n % 5)", playing: true, generation: s.playGen), now: start + t)
            }
            sent += events(&s, .position(max(0.1, t - Double(n) * songLength), generation: s.playGen), now: start + t)
            t += step
        }
        sent += events(&s, .willQuit(openSeconds: total), now: start + total + 0.2)
        let day = dayActive(sent).first
        return ((day?.seconds ?? 0) / 60, day?.songs ?? 0)
    }

    @Test func tenMinutesOfSpotifyCountAboutTenMinutes() {
        let r = listen(step: 1)
        #expect(abs(r.minutes - 10) / 10 < 0.01 && r.songs == 3)
    }

    @Test func tenMinutesOfAppleMusicOrOwnFilesCountAboutTenMinutes() {
        let r = listen(step: 0.5)
        #expect(abs(r.minutes - 10) / 10 < 0.01 && r.songs == 3)
    }

    /// Hidden window with slow reports: the time of a song change in a long gap counts at most
    /// `dayGapLimit` (5 s); the rest of each gap counts by the place. Under 5 % here.
    @Test func tenMinutesWithSlowReportsCountAboutTenMinutes() {
        let r = listen(step: 10)
        #expect(abs(r.minutes - 10) / 10 < 0.05 && r.songs == 3)
    }

    /// Known error (study 11-30, "too high" 1): Spotify's place comes from the wall clock, so a
    /// Mac sleep of 5 minutes in a song counts as music when the next report comes.
    @Test func aMacSleepCountsAsSpotifyMusic() {
        var s = playing()
        var sent: [BetaEvent] = []
        let start = at(10)
        for t in stride(from: 1.0, through: 120, by: 1) { sent += events(&s, .position(t, generation: s.playGen), now: start + t) }
        // The lid closes for 300 s; the ticker's next report has the place moved by the wall clock.
        sent += events(&s, .position(420, generation: s.playGen), now: start + 420)
        sent += events(&s, .willQuit(openSeconds: 421), now: start + 420.2)
        let minutes = (dayActive(sent).first?.seconds ?? 0) / 60
        withKnownIssue("Spotify's computed place counts a sleep (CLA-205 study)") {
            #expect(abs(minutes - 119.0 / 60) < 0.1)  // what played
        }
        #expect(abs(minutes - 419.0 / 60) < 0.01)  // what counts today
    }

    /// Known error (study 11-30, "too high" 2): with no Spotify state, the ticker sends the
    /// song's length every second after its end, and each report counts 1 s.
    @Test func aTickerWithNoStatesCountsOnAfterTheSongsEnd() {
        var s = playing()
        var sent: [BetaEvent] = []
        let start = at(10)
        for t in stride(from: 1.0, through: 1200, by: 1) {
            sent += events(&s, .position(min(t, 200), generation: s.playGen), now: start + t)  // capped at the length
        }
        sent += events(&s, .willQuit(openSeconds: 1201), now: start + 1200.2)
        let minutes = (dayActive(sent).first?.seconds ?? 0) / 60
        withKnownIssue("the ticker counts past the song's end with no state (CLA-205 study)") {
            #expect(abs(minutes - 199.0 / 60) < 0.1)  // the song played 200 s
        }
        #expect(abs(minutes - 1199.0 / 60) < 0.01)  // what counts today: 20 minutes
    }
}
