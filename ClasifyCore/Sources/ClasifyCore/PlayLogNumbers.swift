import Foundation

/// The forms for a song, a queue entry, a playlist, a title and an error in the play log's lines.
extension PlayLog {
    public func song(_ id: String) -> String { id }
    public func entry(_ id: String?) -> String { id ?? "none" }
    public func playlist(_ id: String) -> String { id }
    public static func title(_ text: String?) -> String { text ?? "-" }
    public static func error(_ error: any Error, status: Int? = nil) -> String {
        let e = error as NSError
        return "\(e.domain) \(e.code) \(e.localizedDescription)"
    }
}
