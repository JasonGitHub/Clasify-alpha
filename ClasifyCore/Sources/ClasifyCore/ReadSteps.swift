import Foundation

/// Read steps (log only, Jason's OK 18:19 JST 12-19; plan builder2/reads-off-main/plan.md, PR 0):
/// the main-thread steps of one library read, each named and timed, so a freeze during a read is
/// no longer "other". One line per read: "read steps: all songs, 775 songs: merge 9.0, order 25.0
/// (main 34.0 ms, longest order 25.0 ms)". Fixed words, counts and ms only: no names, no IDs.
public struct ReadSteps: Sendable {
    public let kind: String
    /// The songs the read gave (a merge knows them only at its end).
    public var songs: Int
    public private(set) var parts: [Part] = []
    /// Where the steps ran: "main", or "off main" for a build on a background task (PR 2).
    public var place = "main"

    public struct Part: Equatable, Sendable {
        public var name: String
        public var ms: Double
    }

    public init(_ kind: String, songs: Int) {
        self.kind = kind
        self.songs = songs
    }

    /// A step took `ms`. A second step of the same name adds to it.
    public mutating func add(_ name: String, ms: Double) {
        if let i = parts.firstIndex(where: { $0.name == name }) { parts[i].ms += ms } else { parts.append(Part(name: name, ms: ms)) }
    }

    /// The step's time since `start`, added.
    public mutating func add(_ name: String, since start: ContinuousClock.Instant) {
        add(name, ms: Self.ms(ContinuousClock.now - start))
    }

    public var line: String {
        let main = parts.reduce(0) { $0 + $1.ms }
        let each = parts.map { "\($0.name) \(Self.text($0.ms))" }.joined(separator: ", ")
        let longest = parts.max { $0.ms < $1.ms }.map { ", longest \($0.name) \(Self.text($0.ms)) ms" } ?? ""
        return "read steps: \(kind), \(songs) song\(songs == 1 ? "" : "s"): \(each.isEmpty ? "-" : each) "
            + "(\(place) \(Self.text(main)) ms\(longest))"
    }

    static func ms(_ d: Duration) -> Double {
        Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15
    }

    static func text(_ ms: Double) -> String { String(format: "%.1f", ms) }
}

/// Read steps (log only): the album lists that `AlbumListCache` builds at their first use after a
/// landing (they build in a frame's view update, where no span named them). A build of
/// `logFrom` ms or more writes "list built: cover flow 9.0 ms"; on the main thread it is also a
/// `lists:<name>` span. With the play log off it only builds.
public enum ListBuilds {
    /// Shorter builds write no line.
    public static let logFrom = 2.0

    static func time<T>(_ name: String, _ make: () -> T) -> T {
        time(name, log: PlayLog.shared, work: nil, onMain: Thread.isMainThread, make)
    }

    /// `work`: the span list (nil: `MainWork.shared`). The span opens before `make` runs, so a
    /// list that `make` builds inside it is its child (Codex on set #1083: recorded after, it was
    /// a sibling and its time counted twice). Only Sendable values cross to the main actor.
    static func time<T>(_ name: String, log: PlayLog, work: MainWork?, onMain: Bool, _ make: () -> T) -> T {
        guard log.isOn else { return make() }
        let span: Int? = onMain ? MainActor.assumeIsolated { (work ?? MainWork.shared).begin("lists:" + name) } : nil
        let start = ContinuousClock.now
        let made = make()
        let ms = ReadSteps.ms(ContinuousClock.now - start)
        if onMain { MainActor.assumeIsolated { (work ?? MainWork.shared).end(span) } }
        if ms >= logFrom { log.add("list built: \(name) \(ReadSteps.text(ms)) ms") }
        return made
    }

    /// The store's read results: their reducer and store time is "read applied: <case> 7.2 ms".
    public static func isReadResult(_ action: Action) -> Bool {
        switch action {
        case .playlistsLoaded, .tracksLoaded, .artistsLoaded, .playlistsRefreshed, .tracksRefreshed, .artTracksRead, .coversFound: true
        default: false
        }
    }
}
