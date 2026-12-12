import ClasifyCore
import Foundation

/// CLA-202 (Jason 17:40 JST 12-12): keeps the main menu's cover addresses between launches, in
/// UserDefaults, so the first main menu draws them from the disk cache before the library read
/// ends. Only cover addresses that `CoverDisk` keeps (`AppState.coversToRemember`); no song
/// names or other library data. A sign-out forgets them. The phone only: the Mac never sets it.
@MainActor
final class PhoneCovers {
    static let key = "phone.mainCovers"
    private let defaults: UserDefaults
    private var saved: [RememberedCover]
    private var wasSignedIn = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        saved = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([RememberedCover].self, from: $0) } ?? []
    }

    /// The covers from the last session, for `.coversRemembered` before `.launch`.
    var remembered: [RememberedCover] { saved }

    /// The ticker calls it: keeps the covers that show while signed in, and forgets them when a
    /// sign-out ends the session. Before the first sign-in of a launch nothing changes, so the
    /// stored login check at launch does not forget them.
    func update(from state: AppState) {
        if state.signedIn {
            wasSignedIn = true
            let covers = state.coversToRemember
            guard !covers.isEmpty, covers != saved, let data = try? JSONEncoder().encode(covers) else { return }
            defaults.set(data, forKey: Self.key)
            saved = covers
        } else if wasSignedIn {
            wasSignedIn = false
            defaults.removeObject(forKey: Self.key)
            saved = []
        }
    }
}
