import Foundation

/// Repeat work (log only): the play log line for a library change notice. Did a playlist
/// really change (added, gone, or a newer `lastModifiedDate`), or did only the library's
/// change time move (suspect: a play updates the play count)? Counts only, never names or IDs.
public enum LibraryChangeLine {
    /// `old`: the kept playlist list (nil when none was kept); `new`: a fresh read.
    public static func playlists(old: [(id: String, modified: Date?)]?, new: [(id: String, modified: Date?)]) -> String {
        guard let old else { return "playlists \(new.count), none kept before" }
        let before = Dictionary(old.map { ($0.id, $0.modified) }, uniquingKeysWith: { a, _ in a })
        let now = Set(new.map(\.id))
        let added = new.filter { before[$0.id] == nil }.count
        let gone = before.keys.filter { !now.contains($0) }.count
        let newer = new.filter { item in
            guard let was = before[item.id], let date = item.modified else { return false }
            return was.map { date > $0 } ?? true
        }.count
        let dated = new.filter { $0.modified != nil }.count
        return "playlists \(old.count) -> \(new.count), new \(added), gone \(gone), newer \(newer), dates known \(dated) of \(new.count)"
    }

    /// How long after the last song start the library changed, or nil when either is unknown.
    public static func sincePlay(modified: Date?, lastPlaying: Date?) -> String {
        guard let modified, let lastPlaying else { return "last song start -" }
        let ms = Int((modified.timeIntervalSince(lastPlaying) * 1000).rounded())
        return "library changed \(ms) ms after the last song start"
    }
}
