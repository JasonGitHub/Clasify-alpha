import Foundation

/// The saved library lists are gone (Jason "Yes, remove it" 16:18 JST 12-26). iPhone builds
/// 142-143 wrote them to `lists.json` in the Caches folder: at launch the iPhone removes that
/// file, unread, so no list stays on disk. An actor, so the work runs off the main actor.
public actor LeftOverLists {
    public static let name = "lists.json"
    public nonisolated let url: URL

    public init(url: URL) { self.url = url }

    /// The file in the app's Caches folder, or nil when there is no Caches folder.
    public static func inCaches() -> LeftOverLists? {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        return LeftOverLists(url: caches.appendingPathComponent(name))
    }

    /// Removes the file; its play log line (size only), or nil when there is none.
    public func remove() -> String? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let bytes = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        try? FileManager.default.removeItem(at: url)
        return "saved lists file: removed, saved lists off (\(CoverIDFile.kb(bytes)) KB)"
    }
}
