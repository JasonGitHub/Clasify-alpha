/// CLA-274 (Jason "Ok" 01:07 JST 12-14): on the iPhone, a library change (a sync, an edit on
/// another device) reads the playlists again, so lists that read empty during a sync fill in
/// with no reopen. Only after a settled check of the media library's change notices that found
/// the same account; at most once per `Retry.rereadAfter`. A change inside that time waits
/// for its end instead of being dropped, so the last change of a sync is always read.
public struct LibrarySyncReread: Equatable, Sendable {
    /// When the last reread ran, in seconds on any steady clock.
    public private(set) var lastAt: Double?
    public static let gap = Double(Retry.rereadAfter.components.seconds)

    public init() {}

    public enum Step: Equatable, Sendable {
        /// No reread: not a library change, or not the same account.
        case none
        /// Reread now.
        case now
        /// Reread after this many seconds (the rest of the gap).
        case after(Double)
    }

    /// What a check's result asks for. `libraryChanged`: a media library change notice came
    /// since the last check. Call `ran(at:)` when the reread runs.
    public func step(_ result: AccountCheck, libraryChanged: Bool, at now: Double) -> Step {
        guard libraryChanged, result == .same else { return .none }
        guard let lastAt, now - lastAt < Self.gap else { return .now }
        return .after(lastAt + Self.gap - now)
    }

    /// A check that could not tell the account (an empty read during a sync, a failed read) keeps
    /// a library change waiting for the next check (Codex on #794); any other result uses it up.
    public static func keepsChange(_ result: AccountCheck) -> Bool { result == .emptyNow || result == .unread }

    public mutating func ran(at now: Double) { lastAt = now }

    /// A sign out or a new account: the next change rereads at once.
    public mutating func reset() { lastAt = nil }
}

/// CLA-274: a playlist read with no name came while the library was not ready (build 61: 8
/// catalog playlists with an empty name and 0 songs after an account switch). Such a read is
/// used once but not kept, so the next ask reads again.
public enum PlaylistReadCheck {
    public static func keep(name: String) -> Bool { !name.isEmpty }
    /// The playlist list is kept only when every playlist has a name.
    public static func keep(names: [String]) -> Bool { names.allSatisfy(keep(name:)) }
}
