import Testing
@testable import ClasifyCore

/// The big letter's steps (`AppState.letterJump`) and the letter rule (`Album.letter`).
@Suite struct CoverFlowLettersTests {
    /// CTO: `letterJump` and `Album.letter` use the same letter rule. A walk from the first album
    /// to the last, one letter at a time, lands on the first album of every letter in order, and
    /// on nothing else.
    @Test func aLetterWalkLandsOnEachFirstInOrder() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLetterWalkLandsOnEachFirstInOrder") }

        let names = ["1989", "2046", "Abba", "abbey", "Air", "Ä la carte", "Beck", "björk", "Cake", "Cher", "Ça va",
                     "Doves", "The Doors", "Eno", "Zero", "Zoo", "ÉPI", "Écho", "_x", "Ölé", "Ömer"]
        let albums = withCoverFlow(names).coverFlowAlbums
        let firsts = albums.indices.filter { $0 == 0 || Album.letter(albums[$0].name) != Album.letter(albums[$0 - 1].name) }
        var i = 0, landed = [0]
        while true {
            let next = AppState.letterJump(from: i, by: 1, in: albums)
            if next == i { break }
            landed.append(next)
            i = next
        }
        #expect(landed == firsts, "letter walk \(landed) vs firsts \(firsts)")
        // And back, from the last album: each step lands on a first, the first album at the end.
        var back: [Int] = []
        i = albums.count - 1
        while i > 0 {
            i = AppState.letterJump(from: i, by: -1, in: albums)
            back.append(i)
        }
        #expect(back.allSatisfy(firsts.contains) && back.last == 0)
        // Each letter is one run in the order (no letter comes twice).
        let letters = firsts.map { Album.letter(albums[$0].name) }
        #expect(Set(letters).count == letters.count, "a letter shows twice: \(letters)")
    }
}
