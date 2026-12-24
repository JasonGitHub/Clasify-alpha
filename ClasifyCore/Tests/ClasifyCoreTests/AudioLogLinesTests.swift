import Testing
@testable import ClasifyCore

/// CLA-321, CLA-325 (log only): the play log lines about the audio session, the interrupted
/// player, the network and a failed start.
@Suite struct AudioLogLinesTests {
    let session = AudioLogLines.session(category: "AVAudioSessionCategoryAmbient", otherAudio: false)

    @Test func interruptionLines() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) interruptionLines") }

        #expect(AudioLogLines.interruptionBegan(reason: "appWasSuspended", wasSuspended: true)
            == "audio interruption began: reason appWasSuspended, was suspended yes")
        #expect(AudioLogLines.interruptionBegan(reason: nil, wasSuspended: nil)
            == "audio interruption began: reason -, was suspended -")
        #expect(AudioLogLines.interruptionEnded(shouldResume: false) == "audio interruption ended: should resume no")
    }

    @Test func routeLineHasPortTypesOnly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) routeLineHasPortTypesOnly") }

        #expect(AudioLogLines.routeChanged(reason: "oldDeviceUnavailable", outputs: ["BluetoothA2DPOutput"])
            == "audio route changed: reason oldDeviceUnavailable, outputs BluetoothA2DPOutput")
        #expect(AudioLogLines.routeChanged(reason: "categoryChange", outputs: [])
            == "audio route changed: reason categoryChange, outputs none")
    }

    @Test func sessionAndInterruptedLines() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) sessionAndInterruptedLines") }

        #expect(session == "category AVAudioSessionCategoryAmbient, other audio no")
        #expect(AudioLogLines.setActive(why: "app active", error: nil, session: session)
            == "our audio session on (app active): ok, category AVAudioSessionCategoryAmbient, other audio no")
        #expect(AudioLogLines.setActive(why: "start", error: "NSOSStatusErrorDomain 560030580", session: session)
            == "our audio session on (start): error NSOSStatusErrorDomain 560030580, category AVAudioSessionCategoryAmbient, other audio no")
        #expect(AudioLogLines.interrupted(true, status: "interrupted", session: session)
            == "player interrupted: category AVAudioSessionCategoryAmbient, other audio no")
        #expect(AudioLogLines.interrupted(false, status: "playing", session: session)
            == "player no longer interrupted, status playing: category AVAudioSessionCategoryAmbient, other audio no")
        #expect(AudioLogLines.stillInterrupted(after: "play()", session: session)
            == "play() returned ok but the player is still interrupted: category AVAudioSessionCategoryAmbient, other audio no")
    }

    @Test func prepareLines() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) prepareLines") }

        let network = AudioLogLines.network(satisfied: true, interface: "wifi", constrained: false, expensive: false,
                                            ipv4: true, ipv6: false, dns: true)
        #expect(network == "network satisfied wifi, constrained no, expensive no, ipv4 yes, ipv6 no, dns yes")
        #expect(AudioLogLines.networkChanged(network) == "network satisfied wifi, constrained no, expensive no, ipv4 yes, ipv6 no, dns yes (changed)")
        #expect(AudioLogLines.prepareStart(load: 7, readsInFlight: 3, rereadMs: 4200, network: network)
            == "player load 7 prepare start: catalog reads in flight 3, last library reread started 4200 ms ago, network satisfied wifi, constrained no, expensive no, ipv4 yes, ipv6 no, dns yes")
        #expect(AudioLogLines.prepareStart(load: 3, readsInFlight: 0, rereadMs: nil, network: nil,
                                           app: AudioLogLines.app(active: true, sinceReturnMs: 12000))
            == "player load 3 prepare start: catalog reads in flight 0, no library reread yet, network unknown, app active yes, back 12000 ms ago")
        #expect(AudioLogLines.app(active: nil, sinceReturnMs: nil) == "app active -, no return yet")
        #expect(AudioLogLines.prepareStart(load: 4, readsInFlight: 1, rereadMs: nil, network: nil, app: nil, checkInFlight: true)
            == "player load 4 prepare start: catalog reads in flight 1, no library reread yet, network unknown, check after a failed start in flight yes")
        #expect(AudioLogLines.prepareStart(load: 4, readsInFlight: 1, rereadMs: nil, network: nil, app: nil, checkInFlight: false)
            == "player load 4 prepare start: catalog reads in flight 1, no library reread yet, network unknown, check after a failed start in flight no")
        #expect(AudioLogLines.prepareStart(load: 1, readsInFlight: 0, rereadMs: nil, network: nil)
            == "player load 1 prepare start: catalog reads in flight 0, no library reread yet, network unknown")
        #expect(AudioLogLines.startFailed(load: 7, ms: 6512, domain: "MPMusicPlayerControllerErrorDomain", code: 6,
                                          keys: ["NSUnderlyingError", "NSLocalizedDescription"], underlying: ("NSURLErrorDomain", -1001), kind: .timedOut)
            == "player load 7 start failed after 6512 ms: MPMusicPlayerControllerErrorDomain 6, info keys NSLocalizedDescription,NSUnderlyingError, underlying NSURLErrorDomain -1001, kind timedOut")
        #expect(AudioLogLines.startFailed(load: 2, ms: 10, domain: "D", code: 1, keys: [], underlying: nil, kind: .other)
            == "player load 2 start failed after 10 ms: D 1, info keys none, underlying none, kind other")
        #expect(AudioLogLines.probe(load: 2, ms: 830, outcome: .found) == "player load 2 check after the failed start: catalog read found, 830 ms")
        #expect(AudioLogLines.probe(load: 2, ms: 9001, outcome: .error(domain: "NSURLErrorDomain", code: -1001))
            == "player load 2 check after the failed start: catalog read error NSURLErrorDomain -1001, 9001 ms")
        #expect(AudioLogLines.probe(load: 2, ms: 0, outcome: .noCatalogID) == "player load 2 check after the failed start: catalog read not run, no catalog ID, 0 ms")
        #expect(AudioLogLines.song(load: 4, library: true, downloaded: false) == "player load 4 song: library yes, downloaded no")
        #expect(AudioLogLines.song(load: 4, library: false, downloaded: nil) == "player load 4 song: library no, downloaded -")
    }

    /// The kind comes from the texts developers report; any other text is "other", and the
    /// underlying error's text wins over the top error's.
    @Test func startFailKinds() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) startFailKinds") }

        #expect(StartFailKind.of(["Remote call timed out", "Prepare to play failed"]) == .timedOut)
        #expect(StartFailKind.of(["Preparing queue timed out"]) == .timedOut)
        #expect(StartFailKind.of([nil, "Failed to prepare to play"]) == .failedToPrepare)
        #expect(StartFailKind.of(["Prepare queue failed with unexpected start item"]) == .failedToPrepare)
        #expect(StartFailKind.of(["Queue was interrupted by another queue"]) == .interruptedByQueue)
        #expect(StartFailKind.of(["prepareToPlay failed [no target descriptor]"]) == .noQueue)
        #expect(StartFailKind.of(["Failed to obtain remoteObject [nil server]"]) == .noServer)
        #expect(StartFailKind.of(["something new"]) == .other)
        #expect(StartFailKind.of([]) == .other)
        #expect(StartFailKind.of([nil, nil]) == .other)
    }

    /// The check after a failed start runs once per failed load.
    @Test func theCheckRunsOncePerFailure() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCheckRunsOncePerFailure") }

        var once = OncePerLoad()
        let first = once.first(5)
        let again = once.first(5)
        let next = once.first(6)
        #expect(first && !again && next)
    }

    /// CLA-344: the Play lines.
    @Test func playLines() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) playLines") }

        #expect(AudioLogLines.resume(prepared: false, status: "paused", interruptionEndedMs: 400, shouldResume: false,
                                     readsInFlight: 1, network: "network satisfied wifi")
            == "player play: prepared no, status paused, interruption ended 400 ms ago, should resume no, catalog reads in flight 1, network satisfied wifi")
        #expect(AudioLogLines.resume(prepared: true, status: "paused", interruptionEndedMs: nil, shouldResume: nil, readsInFlight: 0, network: nil)
            == "player play: prepared yes, status paused, no interruption yet, catalog reads in flight 0, network unknown")
        #expect(AudioLogLines.playReturned(ms: 1796, status: "playing") == "player play() returned after 1796 ms, status playing")
        #expect(AudioLogLines.playMove(.moved(ms: 2400), status: "playing") == "player play: time moved after 2400 ms")
        #expect(AudioLogLines.playMove(.noMove, status: "playing") == "player play: no time move within 5000 ms, status playing")
    }

    /// CLA-344: the watch only reads: it waits while the time stands still, reports the first
    /// move or no move after 5 s, and a pause, a new load or a stop end it.
    @Test func playMoveWatch() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) playMoveWatch") }

        let watch = PlayMoveWatch(load: 3, time: 71, at: 100)
        #expect(watch.check(time: 71, at: 101) == nil)
        #expect(watch.check(time: 71.1, at: 102) == nil)  // under the step: the same place
        #expect(watch.check(time: 71.5, at: 102.4) == .moved(ms: 2400))
        #expect(watch.check(time: 71, at: 105) == .noMove)
        #expect(watch.holds(load: 3, wantsPlay: true, stopped: false))
        #expect(!watch.holds(load: 3, wantsPlay: false, stopped: false))  // a pause
        #expect(!watch.holds(load: 4, wantsPlay: true, stopped: false))   // a new load
        #expect(!watch.holds(load: 3, wantsPlay: true, stopped: true))    // a stop (sign out stops the player)
    }

    @Test func libraryChangedLine() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) libraryChangedLine") }

        #expect(AudioLogLines.libraryChanged(sinceLastMs: nil, modifiedAgoMs: 120) == "media library changed, first, library modified 120 ms ago")
        #expect(AudioLogLines.libraryChanged(sinceLastMs: 4000, modifiedAgoMs: nil)
            == "media library changed, 4000 ms after the last, library modified -")
    }
}
