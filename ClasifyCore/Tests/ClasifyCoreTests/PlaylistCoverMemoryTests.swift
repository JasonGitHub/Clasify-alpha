import Testing
@testable import ClasifyCore

/// CLA-246: a reread that hits the time limit keeps the covers of the last read.
@Test func aLateCoverReadKeepsTheLastCovers() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLateCoverReadKeepsTheLastCovers") }

    var memory = PlaylistCoverMemory<String>()
    // The first read came in time.
    let first = ["a": "A1", "b": "B1"]
    memory.keep(first)
    #expect(memory.covers(for: ["a", "b"], answer: first) == ["a": "A1", "b": "B1"])
    // The next read hit the limit: the known covers stay.
    #expect(memory.covers(for: ["a", "b", "c"], answer: nil) == ["a": "A1", "b": "B1"])
    // Its late answer is kept, and the next reread shows it.
    #expect(memory.keep(["b": "B2", "c": "C2"]) == 2)
    #expect(memory.covers(for: ["a", "b", "c"], answer: nil) == ["a": "A1", "b": "B2", "c": "C2"])
}

/// An answer in time wins; a playlist it has no cover for keeps the known one; playlists that
/// left the list are not shown.
@Test func anAnswerInTimeWinsAndGapsKeepTheKnownCover() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAnswerInTimeWinsAndGapsKeepTheKnownCover") }

    var memory = PlaylistCoverMemory<String>()
    memory.keep(["a": "A1", "b": "B1", "gone": "G"])
    let answer = ["a": "A2"]
    memory.keep(answer)
    #expect(memory.covers(for: ["a", "b"], answer: answer) == ["a": "A2", "b": "B1"])
    #expect(memory.known["a"] == "A2")
}

/// Log out forgets the covers.
@Test func logOutForgetsTheKnownPlaylistCovers() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) logOutForgetsTheKnownPlaylistCovers") }

    var memory = PlaylistCoverMemory<String>()
    memory.keep(["a": "A1"])
    memory.forget()
    #expect(memory.known.isEmpty)
    #expect(memory.covers(for: ["a"], answer: nil).isEmpty)
}

/// An answer from a read that started before a log out does not come back after it.
@Test func anAnswerFromBeforeLogOutIsDropped() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAnswerFromBeforeLogOutIsDropped") }

    var memory = PlaylistCoverMemory<String>()
    let started = memory.generation
    memory.forget()
    #expect(memory.keep(["a": "Old"], from: started) == nil)
    #expect(memory.known.isEmpty)
    #expect(memory.keep(["a": "New"], from: memory.generation) == 1)
    #expect(memory.known == ["a": "New"])
}
