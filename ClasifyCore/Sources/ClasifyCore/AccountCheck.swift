/// CLA-269 (Jason 22:50 JST 12-13): the iPhone's account watch compares two reads of the
/// library's keys (the IDs of its first playlists and songs; MusicKit's library IDs belong to
/// one account). A new account is: two reads with keys that share none, or (CTO 22:58 JST
/// 12-13, Jason's own case) a library that had keys and then reads empty twice, about 5 s
/// apart, with no error. A normal change (a song added, a playlist edited, a sync) keeps most
/// keys. One empty read does nothing: a library that syncs can read empty for a moment.
public enum AccountCheck: Equatable, Sendable {
    /// No earlier read to compare with: this read becomes the base.
    case first
    /// At least one key is the same.
    case same
    /// Both reads have keys, and none is the same: a new account.
    case changed
    /// The new read has no keys, the first time. The base stays; with a base, check again.
    case emptyNow
    /// The base had keys, and the library read empty twice: a new account.
    case emptyTwice
    /// The read failed. Nothing is done, and the base stays.
    case unread

    /// `emptyBefore`: the check before this one was `emptyNow` with the same base.
    public init(old: Set<String>?, new: Set<String>?, emptyBefore: Bool = false) {
        let hadKeys = !(old ?? []).isEmpty
        guard let new else { self = .unread; return }
        guard !new.isEmpty else { self = hadKeys && emptyBefore ? .emptyTwice : .emptyNow; return }
        guard let old, hadKeys else { self = .first; return }
        self = old.isDisjoint(with: new) ? .changed : .same
    }

    /// The app then acts as after `.accountChanged`.
    public var isNewAccount: Bool { self == .changed || self == .emptyTwice }

    /// For the play log.
    public var words: String {
        switch self {
        case .first: "first read"
        case .same: "same account"
        case .changed: "new account"
        case .emptyNow: "library empty now"
        case .emptyTwice: "library empty twice, treated as new account"
        case .unread: "read failed, nothing done"
        }
    }
}
