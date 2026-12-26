/// #1232 (log only): the play log line when Now Playing shows the blue-grey square for a song
/// that has a cover. Kinds and yes/no answers only: no cover IDs, song IDs or names (CTO rule).
public enum NowCoverSquare {
    /// One asked cover ID, as the cover loader sees it.
    public struct Ask: Equatable, Sendable {
        public enum Kind: String, Sendable { case library = "library ID", address, other = "other ID" }
        public var kind: Kind
        public var inMemory: Bool, pending: Bool, wanted: Bool, heldOnly: Bool, failed: Bool

        public init(kind: Kind, inMemory: Bool, pending: Bool, wanted: Bool, heldOnly: Bool, failed: Bool) {
            self.kind = kind
            self.inMemory = inMemory
            self.pending = pending
            self.wanted = wanted
            self.heldOnly = heldOnly
            self.failed = failed
        }
    }

    /// The kind of a cover ID: an Apple Music library cover (`LibraryCover`), an https address
    /// (Apple's image server), or else another ID (a Spotify cover ID).
    public static func kind(_ id: String) -> Ask.Kind {
        if LibraryCover.parse(id) != nil { return .library }
        return id.hasPrefix("https://") || id.hasPrefix("http://") ? .address : .other
    }

    /// The line. `lastSame`: the last cover shown had an asked ID (nil: none shown yet in this view).
    /// `afterFlight`: Now Playing came by a cover's flight. `age`: seconds since the view showed.
    public static func line(_ asks: [Ask], lastSame: Bool?, afterFlight: Bool, age: Double) -> String {
        let each = asks.enumerated().map { i, a in
            "\(i + 1) \(a.kind.rawValue): memory \(LogText.yesNo(a.inMemory)), pending \(LogText.yesNo(a.pending)), wanted \(LogText.yesNo(a.wanted)), "
                + "held only \(LogText.yesNo(a.heldOnly)), failed \(LogText.yesNo(a.failed))"
        }
        let ms = Int((max(0, age) * 1000).rounded())
        return "now cover square: \(asks.count) asked [" + each.joined(separator: "; ") + "], last cover same ID "
            + LogText.yesNo(lastSame, unknown: "none") + ", after flight \(LogText.yesNo(afterFlight)), view age \(ms) ms"
    }
}
