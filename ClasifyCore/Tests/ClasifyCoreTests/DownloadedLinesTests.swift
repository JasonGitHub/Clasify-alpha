import Testing
@testable import ClasifyCore

/// CLA-365 way A (log only): the downloaded-only probe's lines and when they come.
@Suite struct DownloadedLinesTests {
    @Test func theCountsLine() {
        #expect(DownloadedLines.counts(songs: 12, albums: 2, playlists: 0, ms: 340, result: .ok, why: .launch, network: true)
            == "downloaded: songs 12, albums 2, playlists 0, read 340 ms, ok, why launch, network satisfied")
        #expect(DownloadedLines.counts(songs: 5, albums: 1, playlists: 1, ms: 80, result: .ok, why: .noNetwork, network: false)
            == "downloaded: songs 5, albums 1, playlists 1, read 80 ms, ok, why no network, network unsatisfied")
    }

    /// A read that failed or ran out of time has no counts.
    @Test func noCountsShowADash() {
        #expect(DownloadedLines.counts(songs: nil, albums: nil, playlists: nil, ms: 10_000, result: .timedOut, why: .launch, network: nil)
            == "downloaded: songs -, albums -, playlists -, read 10000 ms, timed out, why launch, network unknown")
        #expect(DownloadedLines.counts(songs: nil, albums: nil, playlists: nil, ms: 20, result: .failed, why: .noNetwork, network: false)
            == "downloaded: songs -, albums -, playlists -, read 20 ms, failed, why no network, network unsatisfied")
    }

    @Test func theSongLine() {
        #expect(DownloadedLines.song(downloaded: true, cover: .disk) == "downloaded: song with no network, downloaded yes, cover disk")
        #expect(DownloadedLines.song(downloaded: false, cover: .memory) == "downloaded: song with no network, downloaded no, cover memory")
        #expect(DownloadedLines.song(downloaded: nil, cover: .noCover) == "downloaded: song with no network, downloaded unknown, cover none")
    }

    @Test func theLaunchReadRunsOnce() {
        var gate = DownloadedLines.Gate()
        let got = (0..<3).map { _ in gate.launch() }  // `#expect` cannot call a mutating method
        #expect(got == [true, false, false])
    }

    /// Only a change from satisfied to unsatisfied: not the first path, not unsatisfied again.
    @Test func theReadRunsWhenTheNetworkGoes() {
        var gate = DownloadedLines.Gate()
        // The first path (unsatisfied) is no change: the launch read covers it.
        let got = [false, false, true, false, false, true, false].map { gate.path(satisfied: $0) }
        #expect(got == [false, false, false, true, false, false, true])
    }

    @Test func aSongLineForEachNewSongWithNoNetwork() {
        var gate = DownloadedLines.Gate()
        let steps: [(String?, Bool?)] = [
            (nil, false),
            ("a", false),  // a start with no network: a line
            ("a", false),  // the same song: one line only
            ("b", false),  // Next
            ("c", true),  // a network: no line
            ("d", nil),  // no path seen yet: no line
            ("d", false),  // already on screen when the network went: no line
            (nil, false),  // stopped
            ("d", false),  // started again: a line
        ]
        let got = steps.map { gate.song($0.0, satisfied: $0.1) }
        #expect(got == [false, true, false, true, false, false, false, false, true])
    }

    @Test func theProbeIsOnThePhoneOnly() {
        #expect(Features(.phone).downloadedProbe && !Features(.mac).downloadedProbe && !Features(.macStore).downloadedProbe)
    }
}
