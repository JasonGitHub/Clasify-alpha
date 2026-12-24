import Testing
@testable import ClasifyCore

/// CLA-272: the iPhone's audio quality mark on Now Playing, and its Settings row "Audio Quality".
@Suite struct AudioBadgeTests {
    func phonePlaying(_ track: String = "a") -> AppState {
        var s = mainMenu()
        s.platform = .phone
        s.current = TrackRef(playlist: "p", track: track)
        s.isPlaying = true
        return s
    }

    @Test func theReportForTheCurrentSongShowsItsMark() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theReportForTheCurrentSongShowsItsMark") }

        var s = phonePlaying()
        #expect(s.audioBadge == nil)  // nothing reported yet
        send(&s, .audioBadge(.dolbyAtmos, track: "a"))
        #expect(s.audioBadge == .dolbyAtmos)
        send(&s, .audioBadge(nil, track: "a"))  // another quality: no mark
        #expect(s.audioBadge == nil)
        for badge in AudioBadge.allCases {
            send(&s, .audioBadge(badge, track: "a"))
            #expect(s.audioBadge == badge)
        }
    }

    @Test func aLateReportForAnEarlierSongIsDropped() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLateReportForAnEarlierSongIsDropped") }

        var s = phonePlaying("b")
        send(&s, .audioBadge(.lossless, track: "b"))
        send(&s, .audioBadge(.dolbyAtmos, track: "a"))  // late, from the song before
        #expect(s.audioBadge == .lossless && s.audioReport == AudioBadgeReport(.lossless, track: "b"))
    }

    @Test func aPauseKeepsTheMarkAndAnotherSongHasNoneUntilItsReport() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPauseKeepsTheMarkAndAnotherSongHasNoneUntilItsReport") }

        var s = phonePlaying()
        send(&s, .audioBadge(.hiResLossless, track: "a"))
        send(&s, .trackChanged("a", playing: false, generation: s.playGen))  // paused
        #expect(s.audioBadge == .hiResLossless)
        send(&s, .trackChanged("b", playing: true, generation: s.playGen))  // the next song
        #expect(s.current?.track == "b" && s.audioBadge == nil)
        send(&s, .audioBadge(.dolbyAudio, track: "b"))
        #expect(s.audioBadge == .dolbyAudio)
    }

    /// CLA-318: the player sends each report once. When it comes before the store has its song
    /// as current, the mark must show when the song becomes current, not wait for a new report.
    @Test func aReportThatComesBeforeItsSongShowsWhenTheSongIsCurrent() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aReportThatComesBeforeItsSongShowsWhenTheSongIsCurrent") }

        var s = phonePlaying("a")
        send(&s, .audioBadge(.lossless, track: "b"))  // the report first
        #expect(s.audioBadge == nil)  // "a" is still current
        send(&s, .trackChanged("b", playing: true, generation: s.playGen))
        #expect(s.audioBadge == .lossless)
        send(&s, .trackChanged("c", playing: true, generation: s.playGen))  // the next song has none yet
        #expect(s.audioBadge == nil)
    }

    /// Codex on #865: a late report for the song before is not kept for a later pick of that song.
    @Test func aLateReportIsNotShownForAPickOfItsSong() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLateReportIsNotShownForAPickOfItsSong") }

        var s = playing(0)  // Focus track 0
        s.platform = .phone
        send(&s, .trackChanged("f1", playing: true, generation: s.playGen))
        send(&s, .audioBadge(.lossless, track: "f0"))  // late, from the song before
        send(&s, .menu, .wheel(-99), .select)  // Focus track 0 again
        #expect(s.current?.track == "f0" && s.loadPending)
        #expect(s.audioBadge == nil && s.audioReportAhead == nil)  // waits for the new report
    }

    /// Codex on #784: A, then B, then A again shows no mark until A's new report.
    @Test func aReturnToAnEarlierSongWaitsForItsNewReport() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aReturnToAnEarlierSongWaitsForItsNewReport") }

        var s = phonePlaying()
        send(&s, .audioBadge(.lossless, track: "a"))
        send(&s, .trackChanged("b", playing: true, generation: s.playGen))
        #expect(s.audioReport == nil)
        send(&s, .trackChanged("a", playing: true, generation: s.playGen))
        #expect(s.audioBadge == nil)
        send(&s, .audioBadge(.dolbyAtmos, track: "a"))
        #expect(s.audioBadge == .dolbyAtmos)
        s.current = nil  // playback stopped
        #expect(s.audioReport == nil)
    }

    @Test func theMacKeepsNoReportAndHasNoRow() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacKeepsNoReportAndHasNoRow") }

        var s = mainMenu()
        s.current = TrackRef(playlist: "p", track: "a")
        send(&s, .audioBadge(.lossless, track: "a"))
        #expect(s.audioReport == nil && s.audioBadge == nil)
        #expect(!Features(.mac).audioBadge && !Features(.macStore).audioBadge && Features(.phone).audioBadge)
        #expect(!s.rows(for: Frame(screen: .settings)).contains(.audioQuality))
    }

    /// After Lock Screen; Show by default; Select flips it; Hide hides the mark and is saved.
    @Test func theAudioQualityRowHidesTheMarkAndIsSaved() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theAudioQualityRowHidesTheMarkAndIsSaved") }

        var s = phonePlaying()
        send(&s, .audioBadge(.lossless, track: "a"))
        s.stack.append(Frame(screen: .settings))
        s.stack.append(Frame(screen: .settingsGroup(.music)))  // CLA-373: the Music group's last row
        let rows = s.rows(for: s.top)
        #expect(rows.last == .audioQuality)
        #expect(s.audioQuality)
        s.top.sel = rows.firstIndex(of: .audioQuality) ?? -1
        send(&s, .select)
        #expect(!s.audioQuality && s.top.screen == .settingsGroup(.music) && s.audioBadge == nil)
        #expect(s.audioReport != nil)  // Show again shows the mark at once
        let store = FakeSettings()
        s.settings.save(to: store)
        #expect(store.values["settings.audioQuality"] == "false")
        #expect(!Settings(from: store).audioQuality)
        send(&s, .select)
        #expect(s.audioQuality && s.audioBadge == .lossless)
        s.settings.save(to: store)
        #expect(store.values["settings.audioQuality"] == nil)  // Show writes no key
        #expect(Settings(from: FakeSettings()).audioQuality)
    }
}
