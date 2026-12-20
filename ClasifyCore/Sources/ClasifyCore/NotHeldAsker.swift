/// Cover reload loop, plan 2 (log only, the phone): build 151 loaded the same 8-9 large covers up
/// to 19 times a second, none of them held by the loader (`ArtworkLoader.wanted`). This says
/// where a cover that is not held comes from, from what the loader saw at its last tick: the
/// main menu panel's set now, its next set, the sets the loader keeps for the panel's fade, an
/// older set (and how long ago it was the panel's), the playing song, or other.
/// No names and no IDs leave it: only the kinds, counts and ages.
public struct NotHeldAsker: Sendable {
    /// Where a cover that is not held comes from, in the order the line names them.
    public enum Kind: Int, CaseIterable, Comparable, Sendable {
        case mainArtNow, mainArtNext, mainArtHeld, mainArtOlder, playing, other

        public var words: String {
            switch self {
            case .mainArtNow: "main art now"
            case .mainArtNext: "main art next"
            case .mainArtHeld: "main art held"
            case .mainArtOlder: "main art older set"
            case .playing: "playing"
            case .other: "other"
            }
        }

        public static func < (a: Kind, b: Kind) -> Bool { a.rawValue < b.rawValue }
    }

    /// One answer: the kind, and for an older set how long ago (seconds) it was last the panel's.
    public struct Ask: Equatable, Sendable {
        public let kind: Kind
        public let age: Double?
        public init(_ kind: Kind, age: Double? = nil) { self.kind = kind; self.age = age }
    }

    /// The panel sets kept, newest first.
    public static let ringSize = 8

    private struct Seen: Sendable {
        var ids: Set<String>
        var at: Double
    }

    private var sets: [Seen] = []
    private var now: Set<String> = []
    private var next: Set<String> = []
    private var held: Set<String> = []
    private var playing: Set<String> = []

    public init() {}

    /// The loader's tick: the panel's set (`AppState.mainArt`, small and large IDs), the next set
    /// (`nextArt`), what the loader holds for the panel (`heldMainCovers`) and the playing song's covers.
    public mutating func saw(mainArt: Set<String>, nextArt: Set<String>, held: Set<String>,
                             playing: Set<String>, at time: Double) {
        now = mainArt
        next = nextArt
        self.held = held
        self.playing = playing
        for ids in [mainArt, nextArt] where !ids.isEmpty {
            if let i = sets.firstIndex(where: { $0.ids == ids }) {
                sets[i].at = time
            } else {
                sets.append(Seen(ids: ids, at: time))
            }
        }
        sets.sort { $0.at > $1.at }
        if sets.count > Self.ringSize { sets.removeLast(sets.count - Self.ringSize) }
    }

    /// Where `id` comes from, at `time` (the clock of `saw`).
    public func ask(_ id: String, at time: Double) -> Ask {
        if now.contains(id) { return Ask(.mainArtNow) }
        if next.contains(id) { return Ask(.mainArtNext) }
        if held.contains(id) { return Ask(.mainArtHeld) }
        if let seen = sets.first(where: { $0.ids.contains(id) }) { return Ask(.mainArtOlder, age: max(0, time - seen.at)) }
        if playing.contains(id) { return Ask(.playing) }
        return Ask(.other)
    }

    /// A screen's name for the line, with no list name or ID: "tracks(playlist: ...)" -> "tracks".
    public static func screenName(_ screen: Screen, half: Bool) -> String {
        let name = String(String(describing: screen).prefix { $0 != "(" })
        return half ? name + " (half)" : name
    }
}
