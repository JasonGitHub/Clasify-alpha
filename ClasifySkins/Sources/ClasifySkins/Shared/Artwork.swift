import CoreGraphics
import SwiftUI

/// Album covers for the skins. The app loads them; a skin only asks for one by cover ID and
/// draws it, so skins stay free of network code. A lookup that reads observed state lets the
/// skin redraw when a cover arrives.
public struct Artwork: Sendable {
    let lookup: @MainActor @Sendable (String) -> CGImage?
    let pending: @MainActor @Sendable (String) -> Bool
    let loadedAt: @MainActor @Sendable (String) -> Double?
    /// CLA-308 part 1: a Cover Flow cover's small copy (the phone), drawn while the real cover
    /// is not in memory. Asking starts no load. Nil by default and on the Mac.
    let soft: @MainActor @Sendable (String) -> CGImage?
    /// #1232: the cover's last load failed, or it is an ID that never loads. Then a skin shows
    /// the square, as for a cover that failed. False by default.
    let failed: @MainActor @Sendable (String) -> Bool

    /// `pending` says that a cover is still loading, so a skin can keep the cover it showed.
    /// `loadedAt` gives when a cover in memory arrived, in seconds since the reference date
    /// (`Date.timeIntervalSinceReferenceDate`), so a skin can tell whether it was there when
    /// a cover's turn began. By default, each cover in memory has always been there.
    public init(
        _ lookup: @escaping @MainActor @Sendable (String) -> CGImage?,
        pending: @escaping @MainActor @Sendable (String) -> Bool = { _ in false },
        loadedAt: @escaping @MainActor @Sendable (String) -> Double? = { _ in -.infinity },
        soft: @escaping @MainActor @Sendable (String) -> CGImage? = { _ in nil },
        failed: @escaping @MainActor @Sendable (String) -> Bool = { _ in false }
    ) {
        self.lookup = lookup
        self.pending = pending
        self.loadedAt = loadedAt
        self.soft = soft
        self.failed = failed
    }

    /// No covers: the skins show the blue-grey square.
    public static let none = Artwork { _ in nil }

    @MainActor func image(for coverID: String?) -> CGImage? { coverID.flatMap(lookup) }
    @MainActor func isPending(_ coverID: String?) -> Bool { coverID.map(pending) ?? false }
    @MainActor func hasFailed(_ coverID: String?) -> Bool { coverID.map(failed) ?? false }
}

private struct ArtworkKey: EnvironmentKey {
    static let defaultValue = Artwork.none
}

extension EnvironmentValues {
    /// The covers that the skins draw. Set it with `.environment(\.artwork, ...)`.
    public var artwork: Artwork {
        get { self[ArtworkKey.self] }
        set { self[ArtworkKey.self] = newValue }
    }
}
