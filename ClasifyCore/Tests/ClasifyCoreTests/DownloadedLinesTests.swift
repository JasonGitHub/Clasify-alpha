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
        #expect(gate.launch())
        #expect(!gate.launch())
    }

    /// Only a change from satisfied to unsatisfied: not the first path, not unsatisfied again.
    @Test func theReadRunsWhenTheNetworkGoes() {
        var gate = DownloadedLines.Gate()
        #expect(!gate.path(satisfied: false))  // the first path: the launch read covers it
        #expect(!gate.path(satisfied: false))
        #expect(!gate.path(satisfied: true))
        #expect(gate.path(satisfied: false))
        #expect(!gate.path(satisfied: false))
        #expect(!gate.path(satisfied: true))
        #expect(gate.path(satisfied: false))
    }

    @Test func aSongLineForEachNewSongWithNoNetwork() {
        var gate = DownloadedLines.Gate()
        #expect(!gate.song(nil, satisfied: false))
        #expect(gate.song("a", satisfied: false))
        #expect(!gate.song("a", satisfied: false))  // the same song: one line
        #expect(gate.song("b", satisfied: false))  // Next
        #expect(!gate.song("c", satisfied: true))  // a network: no line
        #expect(!gate.song("d", satisfied: nil))  // no path seen yet: no line
        #expect(!gate.song("d", satisfied: false))  // already on screen when the network went
        #expect(!gate.song(nil, satisfied: false))
        #expect(gate.song("d", satisfied: false))  // back after a stop
    }

    @Test func theProbeIsOnThePhoneOnly() {
        #expect(Features(.phone).downloadedProbe && !Features(.mac).downloadedProbe && !Features(.macStore).downloadedProbe)
    }
}
