import Testing
@testable import ClasifyCore

/// CLA-321, CLA-325 (log only): the play log lines about the audio session, the interrupted
/// player, the network and a failed start.
@Suite struct AudioLogLinesTests {
    let session = AudioLogLines.session(category: "AVAudioSessionCategoryAmbient", otherAudio: false)

    @Test func interruptionLines() {
        #expect(AudioLogLines.interruptionBegan(reason: "appWasSuspended", wasSuspended: true)
            == "audio interruption began: reason appWasSuspended, was suspended yes")
        #expect(AudioLogLines.interruptionBegan(reason: nil, wasSuspended: nil)
            == "audio interruption began: reason -, was suspended -")
        #expect(AudioLogLines.interruptionEnded(shouldResume: false) == "audio interruption ended: should resume no")
    }

    @Test func routeLineHasPortTypesOnly() {
        #expect(AudioLogLines.routeChanged(reason: "oldDeviceUnavailable", outputs: ["BluetoothA2DPOutput"])
            == "audio route changed: reason oldDeviceUnavailable, outputs BluetoothA2DPOutput")
        #expect(AudioLogLines.routeChanged(reason: "categoryChange", outputs: [])
            == "audio route changed: reason categoryChange, outputs none")
    }

    @Test func sessionAndInterruptedLines() {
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
        let network = AudioLogLines.network(satisfied: true, interface: "wifi", constrained: false, expensive: false)
        #expect(network == "network satisfied wifi, constrained no, expensive no")
        #expect(AudioLogLines.prepareStart(load: 7, readsInFlight: 3, rereadMs: 4200, network: network)
            == "player load 7 prepare start: catalog reads in flight 3, last library reread started 4200 ms ago, network satisfied wifi, constrained no, expensive no")
        #expect(AudioLogLines.prepareStart(load: 1, readsInFlight: 0, rereadMs: nil, network: nil)
            == "player load 1 prepare start: catalog reads in flight 0, no library reread yet, network unknown")
        #expect(AudioLogLines.startFailed(load: 7, ms: 6512, domain: "MPMusicPlayerControllerErrorDomain", code: 6,
                                          keys: ["NSUnderlyingError", "NSLocalizedDescription"], underlying: ("NSURLErrorDomain", -1001))
            == "player load 7 start failed after 6512 ms: MPMusicPlayerControllerErrorDomain 6, info keys NSLocalizedDescription,NSUnderlyingError, underlying NSURLErrorDomain -1001")
        #expect(AudioLogLines.startFailed(load: 2, ms: 10, domain: "D", code: 1, keys: [], underlying: nil)
            == "player load 2 start failed after 10 ms: D 1, info keys none, underlying none")
    }

    @Test func libraryChangedLine() {
        #expect(AudioLogLines.libraryChanged(sinceLastMs: nil, modifiedAgoMs: 120) == "media library changed, first, library modified 120 ms ago")
        #expect(AudioLogLines.libraryChanged(sinceLastMs: 4000, modifiedAgoMs: nil)
            == "media library changed, 4000 ms after the last, library modified -")
    }
}
