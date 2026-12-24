import Testing
@testable import ClasifyCore

/// #1232 (log only): the square line names kinds and yes/no answers, never an ID.
@Suite struct NowCoverSquareTests {
    @Test func theKindOfEachCoverID() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theKindOfEachCoverID") }

        #expect(NowCoverSquare.kind(LibraryCover.coverID(persistentID: 0x12, side: 300)) == .library)
        #expect(NowCoverSquare.kind("https://is1-ssl.mzstatic.com/image/thumb/a/1200x1200bb.jpg") == .address)
        #expect(NowCoverSquare.kind("ab67616d0000b273" + String(repeating: "0", count: 24)) == .other)
    }

    @Test func theLineHasNoIDs() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLineHasNoIDs") }

        let id = "https://is1-ssl.mzstatic.com/image/thumb/secret/1200x1200bb.jpg"
        let asks = [
            NowCoverSquare.Ask(kind: NowCoverSquare.kind(id), inMemory: false, pending: false, wanted: true, heldOnly: false, failed: false),
            NowCoverSquare.Ask(kind: .library, inMemory: true, pending: false, wanted: false, heldOnly: true, failed: true),
        ]
        let line = NowCoverSquare.line(asks, lastSame: nil, afterFlight: true, age: 0.0124)
        #expect(line == "now cover square: 2 asked [1 address: memory no, pending no, wanted yes, held only no, failed no; "
            + "2 library ID: memory yes, pending no, wanted no, held only yes, failed yes], last cover same ID none, "
            + "after flight yes, view age 12 ms")
        #expect(!line.contains("mzstatic") && !line.contains("secret"))
        #expect(NowCoverSquare.line([], lastSame: false, afterFlight: false, age: -1)
            == "now cover square: 0 asked [], last cover same ID no, after flight no, view age 0 ms")
    }
}
