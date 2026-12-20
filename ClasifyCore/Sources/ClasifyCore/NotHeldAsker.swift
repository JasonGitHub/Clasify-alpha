/// Cover reload loop, plan 2 (log only, the phone): build 151 loaded the same 8-9 large covers up
/// to 19 times a second, none of them held by the loader (`ArtworkLoader.wanted`). This says
/// where a cover that is not held comes from, from what the loader saw at its last tick: the
/// main menu panel's set now, its next set, the sets the loader keeps for the panel's fade, an
/// older set (and how long ago it was the panel's), the playing song, or other.
/// No names and no IDs leave it: only the kinds, counts and ages.
public struct NotHeldAsker: Sendable {
    /// Where a cover that is not held comes from, in the order the line names them.
    public enum Kind: Int, CaseIterable, Comparable, Sendable {
        case mainArtNow, mainArtNext, mainArtHeld, mainArtOlder, playing, coverFlowAlbum, playlistCover, other

        public var words: String {
            switch self {
            case .mainArtNow: "main art now"
            case .mainArtNext: "main art next"
            case .mainArtHeld: "main art held"
            case .mainArtOlder: "main art older set"
            case .playing: "playing"
            case .coverFlowAlbum: "cover flow album"
            case .playlistCover: "playlist cover"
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

    /// Plan 2 part 2 (152 log: "other" 8-26 a second): which path of the loader started a load.
    public enum Via: Int, CaseIterable, Comparable, Sendable {
        /// A view asked (`ArtworkLoader.image(for:)`), the line of Cover Flow (`startLine`), the
        /// loader's tick (`prefetchNext`), the first run's covers (`prefetch`).
        case view, line, tick, firstRun

        public var words: String {
            switch self {
            case .view: "view"
            case .line: "line"
            case .tick: "tick"
            case .firstRun: "first run"
            }
        }

        public static func < (a: Via, b: Via) -> Bool { a.rawValue < b.rawValue }
    }

    /// The size part of a cover address ("640x640" from ".../640x640bb.jpg"), "library" for an
    /// Apple Music library cover, or "none" when the address has no size: then the server sends
    /// its own size, whatever we asked. Only the size leaves, never the address.
    public static func addressSize(_ coverID: String) -> String {
        if LibraryCover.parse(coverID) != nil { return "library" }
        let last = coverID.split(separator: "/").last.map(String.init) ?? coverID
        let width = last.prefix { $0.isNumber }
        let rest = last.dropFirst(width.count)
        guard !width.isEmpty, rest.first == "x" else { return "none" }
        let height = rest.dropFirst().prefix { $0.isNumber }
        return height.isEmpty ? "none" : "\(width)x\(height)"
    }

    /// Where `id` comes from, at `time` (the clock of `saw`). For a cover that is none of the
    /// main menu's or the playing song's, `coverFlowAlbum` and `playlistCover` say whether it is
    /// a Cover Flow album's cover or a playlist's (asked only then: they read the state's lists).
    public func ask(_ id: String, at time: Double, coverFlowAlbum: () -> Bool = { false },
                    playlistCover: () -> Bool = { false }) -> Ask {
        if now.contains(id) { return Ask(.mainArtNow) }
        if next.contains(id) { return Ask(.mainArtNext) }
        if held.contains(id) { return Ask(.mainArtHeld) }
        if let seen = sets.first(where: { $0.ids.contains(id) }) { return Ask(.mainArtOlder, age: max(0, time - seen.at)) }
        if playing.contains(id) { return Ask(.playing) }
        if playlistCover() { return Ask(.playlistCover) }
        if coverFlowAlbum() { return Ask(.coverFlowAlbum) }
        return Ask(.other)
    }

    /// A screen's name for the line, with no list name or ID: "tracks(playlist: ...)" -> "tracks".
    public static func screenName(_ screen: Screen, half: Bool) -> String {
        let name = String(String(describing: screen).prefix { $0 != "(" })
        return half ? name + " (half)" : name
    }
}
