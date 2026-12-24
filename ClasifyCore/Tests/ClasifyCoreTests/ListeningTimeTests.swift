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
        sent.compactMap { if case .dayActive(let d, _, _, _, _) = $0 { d } else { nil } }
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
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) tenMinutesOfSpotifyCountAboutTenMinutes") }

        let r = listen(step: 1)
        #expect(abs(r.minutes - 10) / 10 < 0.01 && r.songs == 3)
    }

    @Test func tenMinutesOfAppleMusicOrOwnFilesCountAboutTenMinutes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) tenMinutesOfAppleMusicOrOwnFilesCountAboutTenMinutes") }

        let r = listen(step: 0.5)
        #expect(abs(r.minutes - 10) / 10 < 0.01 && r.songs == 3)
    }

    /// Hidden window with slow reports: the time of a song change in a long gap counts at most
    /// `dayGapLimit` (5 s); the rest of each gap counts by the place. Under 5 % here.
    @Test func tenMinutesWithSlowReportsCountAboutTenMinutes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) tenMinutesWithSlowReportsCountAboutTenMinutes") }

        let r = listen(step: 10)
        #expect(abs(r.minutes - 10) / 10 < 0.05 && r.songs == 3)
    }

    /// CLA-209: Spotify's place comes from the wall clock, so the first report after a 5-minute
    /// Mac sleep has a place moved by 300 s. The sleep does not count.
    @Test func aMacSleepDoesNotCountAsMusic() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aMacSleepDoesNotCountAsMusic") }

        var s = playing()
        var sent: [BetaEvent] = []
        let start = at(10)
        for t in stride(from: 1.0, through: 120, by: 1) { sent += events(&s, .position(t, generation: s.playGen), now: start + t) }
        // The lid closes for 300 s; the ticker's next report has the place moved by the wall clock.
        sent += events(&s, .note(.sleep), now: start + 120.5)
        sent += events(&s, .note(.wake), .position(420, generation: s.playGen), now: start + 420)
        sent += events(&s, .position(421, generation: s.playGen), now: start + 421)
        sent += events(&s, .willQuit(openSeconds: 422), now: start + 421.2)
        let day = dayActive(sent).first
        #expect(day?.seconds == 120 && day?.songs == 1)  // 119 s before the sleep, 1 s after the wake
    }

    /// CLA-209: with no Spotify state after a song's end, the ticker reports the end once and
    /// stops, so no time counts past the song. 200 s of music, then 1000 s with no state.
    @Test func theTickerStopsAtTheSongsEnd() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theTickerStopsAtTheSongsEnd") }

        var s = playing()
        var sent: [BetaEvent] = []
        let start = at(10)
        for t in stride(from: 1.0, through: 1200, by: 1) {
            let (place, last) = TickerPlace.next(position: 0, elapsed: t, duration: 200)
            sent += events(&s, .position(place, generation: s.playGen), now: start + t)
            if last { break }
        }
        sent += events(&s, .willQuit(openSeconds: 1201), now: start + 1200.2)
        #expect(dayActive(sent).first?.seconds == 199)  // the reports from 1 s to 200 s
    }

    @Test func theTickerPlaceStopsAtTheLengthAndGoesOnWithNoLength() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theTickerPlaceStopsAtTheLengthAndGoesOnWithNoLength") }

        #expect(TickerPlace.next(position: 10, elapsed: 5, duration: 200) == (15, false))
        #expect(TickerPlace.next(position: 190, elapsed: 10, duration: 200) == (200, true))
        #expect(TickerPlace.next(position: 190, elapsed: 30, duration: 200) == (200, true))
        #expect(TickerPlace.next(position: 190, elapsed: 30, duration: 0) == (220, false))
    }
}
