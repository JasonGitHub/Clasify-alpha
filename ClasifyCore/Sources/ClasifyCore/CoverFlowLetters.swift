/// CLA-308 part 2 (Jason "Yes" 19:40 JST 12-17, mock 2 A; spec design-review/iphone-cx/fast-spin):
/// while the big letter shows, the Cover Flow strip holds one cover per letter: the first album
/// of each letter, in A-to-Z order, and at the place of the letter the spin started in, the
/// album it started on. A wheel step moves one place. The rules are plain values, so they test
/// on Linux; the skin draws the strip (`AppState.coverFlowLetterStrip`).
public enum CoverFlowLetters {
    /// The letter strip: the album index (in `coverFlowAlbums`) of each place, and the place of
    /// the selected album (the strip's target).
    public struct Strip: Equatable, Sendable {
        public let slots: [Int]
        public let place: Int

        public init(slots: [Int], place: Int) {
            self.slots = slots
            self.place = place
        }
    }

    /// The start album goes back to its letter's first album when the target is this many
    /// places from its place (the spec says the drawn strip; the target is testable, CTO 12-17).
    public static let swapDistance = 3

    /// The index of the first album of each letter of `albums` (A to Z order).
    public static func firsts(_ albums: [Album]) -> [Int] {
        var firsts: [Int] = []
        var last: String?
        for (i, album) in albums.enumerated() {
            let letter = Album.letter(album.name)
            if letter != last { firsts.append(i) }
            last = letter
        }
        return firsts
    }

    /// The letter place of the album at `i`.
    public static func place(of i: Int, in albums: [Album]) -> Int {
        place(of: i, firsts: firsts(albums))
    }

    static func place(of i: Int, firsts: [Int]) -> Int {
        max(0, (firsts.lastIndex { $0 <= i }) ?? 0)
    }

    /// The strip for `sel`, with the start album (`start`, an album ID) at its letter's place.
    static func strip(_ albums: [Album], sel: Int, start: String?) -> Strip? {
        guard albums.indices.contains(sel) else { return nil }
        let firsts = firsts(albums)
        var slots = firsts
        if let start, let k = albums.firstIndex(where: { $0.id == start }) {
            slots[place(of: k, firsts: firsts)] = k
        }
        let place = place(of: sel, firsts: firsts)
        slots[place] = sel
        return Strip(slots: slots, place: place)
    }

    /// The start album after a letter step to `sel`: kept while the target is less than
    /// `swapDistance` places away and its place holds it; nil once it should show its first album.
    static func start(_ start: String?, after sel: Int, in albums: [Album]) -> String? {
        guard let start, let k = albums.firstIndex(where: { $0.id == start }) else { return nil }
        let firsts = firsts(albums)
        let from = place(of: k, firsts: firsts), to = place(of: sel, firsts: firsts)
        if abs(to - from) >= swapDistance { return nil }
        if to == from && sel != k { return nil }  // back at its place on another album: it shows that one
        return start
    }

    /// The start album when the letter shows on `sel`: none when `sel` is its letter's first.
    static func begin(at sel: Int, in albums: [Album]) -> String? {
        guard albums.indices.contains(sel), !firsts(albums).contains(sel) else { return nil }
        return albums[sel].id
    }
}
