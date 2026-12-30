import Foundation

/// CLA-452: a song, a queue entry, a playlist and a title as the play log shows them: no
/// name and no ID. A thing gets a number in the order it comes, "#1", "#2", and keeps it until the app
/// closes (in memory only), so a line can still be matched with another one.
extension PlayLog {
    public func song(_ id: String) -> String { number(.song, id) }
    public func entry(_ id: String?) -> String { id.map { number(.entry, $0) } ?? "none" }
    public func playlist(_ id: String) -> String { number(.playlist, id) }

    /// A title's length only: "title 13 characters".
    public static func title(_ text: String?) -> String { text.map { "title \($0.count) characters" } ?? "-" }
}
