import Testing
@testable import ClasifyCore

/// CLA-365 way A (log only): the downloaded-only probe's lines and when they come.
@Suite struct DownloadedLinesTests {
    @Test func theCountsLine() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCountsLine") }

        #expect(DownloadedLines.counts(songs: 12, albums: 2, playlists: 0, ms: 340, result: .ok, why: .launch, network: true)
            == "downloaded: songs 12, albums 2, playlists 0, read 340 ms, ok, why launch, network satisfied")
        #expect(DownloadedLines.counts(songs: 5, albums: 1, playlists: 1, ms: 80, result: .ok, why: .noNetwork, network: false)
            == "downloaded: songs 5, albums 1, playlists 1, read 80 ms, ok, why no network, network unsatisfied")
    }

    /// A read that failed or ran out of time has no counts.
    @Test func noCountsShowADash() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noCountsShowADash") }

        #expect(DownloadedLines.counts(songs: nil, albums: nil, playlists: nil, ms: 10_000, result: .timedOut, why: .launch, network: nil)
            == "downloaded: songs -, albums -, playlists -, read 10000 ms, timed out, why launch, network unknown")
        #expect(DownloadedLines.counts(songs: nil, albums: nil, playlists: nil, ms: 20, result: .failed, why: .noNetwork, network: false)
            == "downloaded: songs -, albums -, playlists -, read 20 ms, failed, why no network, network unsatisfied")
    }

    @Test func theSongLine() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSongLine") }

        #expect(DownloadedLines.song(downloaded: true, cover: .disk) == "downloaded: song with no network, downloaded yes, cover disk")
        #expect(DownloadedLines.song(downloaded: false, cover: .memory) == "downloaded: song with no network, downloaded no, cover memory")
        #expect(DownloadedLines.song(downloaded: nil, cover: .noCover) == "downloaded: song with no network, downloaded unknown, cover none")
    }

    @Test func theLaunchReadRunsOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLaunchReadRunsOnce") }

        var gate = DownloadedLines.Gate()
        let got = (0..<3).map { _ in gate.launch() }  // `#expect` cannot call a mutating method
        #expect(got == [true, false, false])
    }

    /// Only a change from satisfied to unsatisfied: not the first path, not unsatisfied again.
    @Test func theReadRunsWhenTheNetworkGoes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theReadRunsWhenTheNetworkGoes") }

        var gate = DownloadedLines.Gate()
        // The first path (unsatisfied) is no change: the launch read covers it.
        let got = [false, false, true, false, false, true, false].map { gate.path(satisfied: $0) }
        #expect(got == [false, false, false, true, false, false, true])
    }

    /// CLA-397 (P3, Jason "ok" 01:27 JST 12-22): with the Settings row Offline Mode On (a saved
    /// On at launch too), the launch read does not wait the 15 s with a network.
    @Test func theRowOnStartsTheLaunchReadAtOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theRowOnStartsTheLaunchReadAtOnce") }

        typealias Gate = DownloadedLines.Gate
        #expect(!Gate.launchDue(heldFor: 2, satisfied: true))  // as built: waits with a network
        #expect(Gate.launchDue(heldFor: 2, satisfied: true, offline: true))
        #expect(Gate.launchDue(heldFor: 0, satisfied: nil, offline: true))
        #expect(Gate.launchDue(heldFor: Gate.launchHold, satisfied: true))
    }

    /// CLA-397: the row going On reads the set once when none is known; not for the first value
    /// (a saved On: the launch read), not when a set is known, not while it stays On.
    @Test func theRowGoingOnReadsWhenNoSetIsKnown() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theRowGoingOnReadsWhenNoSetIsKnown") }

        var gate = DownloadedLines.Gate()
        let steps: [(Bool, Bool)] = [
            (true, false),  // the first value: no change
            (false, false),
            (true, false),  // Off to On, none known: a read
            (true, false),  // stays On
            (false, false),
            (true, true),  // Off to On, a set known: no read
        ]
        let got = steps.map { gate.settingOn($0.0, known: $0.1) }
        #expect(got == [false, false, true, false, false, false])
        #expect(DownloadedLines.Why.offlineSetting.rawValue == "offline mode on")
    }

    @Test func aSongLineForEachNewSongWithNoNetwork() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSongLineForEachNewSongWithNoNetwork") }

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
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theProbeIsOnThePhoneOnly") }

        #expect(Features(.phone).downloadedProbe && !Features(.mac).downloadedProbe && !Features(.macStore).downloadedProbe)
    }

    // CLA-365 PR B: the real Offline Mode read.

    @Test func theNewReasonsForARead() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theNewReasonsForARead") }

        #expect(DownloadedLines.counts(songs: 3, albums: 1, playlists: 1, ms: 9, result: .ok, why: .libraryChange, network: true)
            .hasSuffix("why library change, network satisfied"))
        #expect(DownloadedLines.counts(songs: 3, albums: 1, playlists: 1, ms: 9, result: .ok, why: .active, network: nil)
            .hasSuffix("why app active, network unknown"))
    }

    @Test func anAccountChangeIsAReason() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAccountChangeIsAReason") }

        #expect(DownloadedLines.counts(songs: 3, albums: 1, playlists: 1, ms: 9, result: .ok, why: .account, network: true)
            .hasSuffix("why account change, network satisfied"))
    }

    /// Codex on #1004: a read that ends just before the account check clears the set, and one
    /// that ends after it is dropped. So a new account session reads again by itself, once its
    /// library is read; before the launch read ran, the launch read does it.
    @Test func aNewAccountSessionReadsTheDownloadedSetAgainOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aNewAccountSessionReadsTheDownloadedSetAgainOnce") }

        var follow = DownloadedLines.SessionRead()
        func step(_ session: Int, launchRan: Bool = true, ready: Bool) -> Bool {
            follow.step(session: session, launchRan: launchRan, ready: ready)
        }
        let r1 = step(0, ready: true)
        #expect(!r1, "the first session is the launch read's")
        let r2 = step(1, ready: false)
        #expect(!r2, "waits for the new library")
        let r3 = step(1, ready: false)
        #expect(!r3)
        let r4 = step(1, ready: true)
        #expect(r4, "reads once the library is read")
        let r5 = step(1, ready: true)
        #expect(!r5, "once only")
        let r6 = step(2, launchRan: false, ready: true)
        #expect(!r6, "the launch read has not run: it reads the new account")
        let r7 = step(2, ready: true)
        #expect(!r7)
        let r8 = step(3, ready: false)
        #expect(!r8)
        let r9 = step(4, ready: false)
        #expect(!r9, "two changes in a row: one read")
        let r10 = step(4, ready: true)
        #expect(r10)
        let r11 = step(4, ready: true)
        #expect(!r11)
    }

    /// The proof line for Jason's phone: the song count to hold against the Music app's
    /// Downloaded count, and how many of them a playlist row can match by catalog ID.
    @Test func theIDsLine() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theIDsLine") }

        #expect(DownloadedLines.ids(songs: 12, catalogIDs: 10, artists: 3, artistNames: 4)
            == "downloaded: ids, songs 12, with a catalog ID 10, artists 3, artist names 4")
        #expect(DownloadedLines.ids(songs: 0, catalogIDs: 0, artists: nil, artistNames: 0)
            == "downloaded: ids, songs 0, with a catalog ID 0, artists -, artist names 0")
    }

    /// CTO Q1: offline before the set is known shows full lists; the line says how long.
    @Test func theUnknownSetLineSaysHowLongOfflineHadNoSet() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theUnknownSetLineSaysHowLongOfflineHadNoSet") }

        var clock = DownloadedLines.UnknownClock()
        #expect(clock.tick(offline: false, known: false, now: 1) == nil)
        #expect(clock.tick(offline: true, known: false, now: 2) == nil)  // starts
        #expect(clock.tick(offline: true, known: false, now: 5) == nil)
        #expect(clock.tick(offline: true, known: true, now: 6.25) == 4250)  // the set came
        #expect(clock.tick(offline: true, known: true, now: 7) == nil)
        #expect(clock.tick(offline: false, known: false, now: 8) == nil)
        #expect(clock.tick(offline: true, known: false, now: 9) == nil)
        #expect(clock.tick(offline: false, known: false, now: 9.5) == 500)  // back online first
        #expect(DownloadedLines.unknown(ms: 4250) == "offline: downloaded set unknown for 4250 ms")
    }

    /// Offline, the player's queue keeps the downloaded songs (by library or catalog ID) and the
    /// picked song, in list order.
    @Test func theOfflineQueueKeepsDownloadedSongsAndThePickedOne() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theOfflineQueueKeepsDownloadedSongsAndThePickedOne") }

        let set = DownloadedSet(songs: ["applemusic:song:l1", "applemusic:song:c3"])
        let rows: [(id: String, catalog: String?)] = [
            ("applemusic:song:l0", nil), ("applemusic:song:l1", "c1"), ("applemusic:song:l2", "c2"),
            ("applemusic:song:l3", "c3"), ("applemusic:song:l4", nil),
        ]
        #expect(set.queueRows(rows, picked: "applemusic:song:l4") == [1, 3, 4])
        #expect(set.queueRows(rows, picked: "applemusic:song:l1") == [1, 3])
        #expect(set.queueRows([], picked: "x").isEmpty)
    }

    /// Codex on #1004: an account change starts a new session, so a downloaded read from the
    /// old account is dropped by the phone (`offlineSession`).
    @Test func anAccountChangeStartsANewDownloadedSession() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAccountChangeStartsANewDownloadedSession") }

        var s = playing(2)
        s.platform = .phone
        s.service = .appleMusic
        let before = s.offlineSession
        send(&s, .downloadedRead(DownloadedSet(songs: ["a"])))
        #expect(s.offlineSession == before)  // a read is no new session
        send(&s, .accountChanged)
        #expect(s.offlineSession != before && s.downloaded == nil)
    }
}

/// Build 131 (Jason 20:55 JST 12-18): after a start with no network, the app did not know which
/// songs are downloaded for 13 s ("offline: downloaded set unknown for 13083 ms"). The launch read
/// waits until the Cover Flow count held for 15 s; with no network it must not wait.
@Suite struct DownloadedLaunchWaitTests {
    @Test func withNoNetworkTheLaunchReadDoesNotWait() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) withNoNetworkTheLaunchReadDoesNotWait") }

        #expect(DownloadedLines.Gate.launchDue(heldFor: 0, satisfied: false))
        #expect(DownloadedLines.Gate.launchDue(heldFor: 0.2, satisfied: false))
    }

    @Test func withANetworkOrAnUnknownPathItWaits15Seconds() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) withANetworkOrAnUnknownPathItWaits15Seconds") }

        for satisfied in [true, nil] as [Bool?] {
            #expect(!DownloadedLines.Gate.launchDue(heldFor: 14.9, satisfied: satisfied))
            #expect(DownloadedLines.Gate.launchDue(heldFor: 15, satisfied: satisfied))
        }
        #expect(DownloadedLines.Gate.launchHold == 15)
    }
}
