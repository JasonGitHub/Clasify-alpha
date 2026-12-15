/// #809 (Jason 08:17 JST 12-14): how an add of the playing song to the library ended. Only the
/// iPhone adds, and only Apple Music songs (`Features.libraryAdd`, `AppState.centerHoldAdds`).
public enum LibraryAdd: Equatable, Sendable {
    /// The song is in the library now.
    case added
    /// The song was in the library already.
    case alreadyIn
    /// The add found no connection.
    case offline
    /// Any other end: no catalog song to add, no permission, or an error.
    case failed

    /// The toast that tells the person how the add ended.
    public var toast: String {
        switch self {
        case .added: "Added to Library"
        case .alreadyIn: "Already in Library"
        case .offline: "You’re offline right now"
        case .failed: "Can’t add this song"
        }
    }
}

/// #809: adds one song to the library. The iPhone gives the store its Apple Music writer; the
/// Mac has none, as its library stays read-only.
@MainActor
public protocol LibraryWriter: AnyObject {
    /// Adds the song with this ID (`AppState.current.track`, the playing song) to the library.
    /// CLA-320: calls `willAdd` once, after its checks, right before the add itself, so the
    /// store can say "Added to Library" at once; not when it ends before an add.
    func add(_ track: String, willAdd: @escaping @MainActor () -> Void) async -> LibraryAdd
}
