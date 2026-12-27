import ClasifyAppleMusic
import ClasifyCore
import CoreGraphics
import MediaPlayer
import UIKit

/// #1453 (Jason 17:07 JST 12-27): the pictures stored with library songs that have no cover from
/// Apple's image server, from Apple's MediaPlayer framework. Read-only and off the main thread. The
/// rules are in `OwnCoverLookUp`. It reads only after the library read, which has the same access
/// (Media & Apple Music), so it never brings up the access question.
actor PhoneOwnCovers: OwnCoverSource {
    private var lookUp = OwnCoverLookUp()
    private var logged = false

    func find(_ songs: [OwnCoverSong]) -> [String: UInt64] {
        guard MPMediaLibrary.authorizationStatus() == .authorized else { return [:] }
        let clock = ContinuousClock(), start = clock.now
        return lookUp.find(songs, in: PhoneMusicItems()) { (clock.now - start) / .seconds(1) }
    }

    func forget() { lookUp.forget() }

    /// One play log line per launch: counts and ms only.
    func libraryRead(check: [OwnCoverSong]) {
        guard !logged, PlayLog.shared.isOn, MPMediaLibrary.authorizationStatus() == .authorized else { return }
        logged = true
        PlayLog.shared.add(lookUp.line(check: check, in: PhoneMusicItems()))
    }
}

/// The phone's music library, by MediaPlayer queries.
struct PhoneMusicItems: OwnCoverItems {
    static func media(_ persistentID: UInt64) -> MPMediaItem? {
        MPMediaQuery(filterPredicates: [MPMediaPropertyPredicate(
            value: NSNumber(value: persistentID), forProperty: MPMediaItemPropertyPersistentID)]).items?.first
    }
    private func plain(_ item: MPMediaItem) -> OwnCoverItem {
        OwnCoverItem(persistentID: item.persistentID, key: LibraryKey.of(title: item.title ?? "", artist: item.artist ?? "", album: item.albumTitle),
                     album: item.albumPersistentID)
    }
    func item(_ persistentID: UInt64) -> OwnCoverItem? { Self.media(persistentID).map(plain) }
    func items(titled title: String) -> [OwnCoverItem] {
        (MPMediaQuery(filterPredicates: [MPMediaPropertyPredicate(value: title, forProperty: MPMediaItemPropertyTitle)]).items ?? []).map(plain)
    }
    func all() -> [OwnCoverItem] { (MPMediaQuery.songs().items ?? []).map(plain) }
    func hasArtwork(_ persistentID: UInt64) -> Bool { Self.media(persistentID)?.artwork != nil }
    func opens(_ persistentID: UInt64) -> Bool { Self.picture(persistentID, side: CoverFlowTiny.side) != nil }

    /// iOS can give no picture at one size and give it at the picture's own size.
    static func picture(_ persistentID: UInt64, side: Int) -> UIImage? {
        guard let artwork = media(persistentID)?.artwork else { return nil }
        return artwork.image(at: CGSize(width: side, height: side)) ?? artwork.image(at: artwork.bounds.size)
    }
}

/// The pictures for `ArtworkLoader`, in memory only. Apart from `PhoneOwnCovers`, so a cover does
/// not wait for a long look-up.
actor PhoneOwnPictures {
    private static let shared = PhoneOwnPictures()

    /// An image from the library. CGImage is immutable, so it is safe to hand to another actor;
    /// the wrapper only says so to the compiler (as `AppleMusicArt.Image`).
    struct Image: @unchecked Sendable { let cgImage: CGImage }

    static let picture: @MainActor (UInt64, Int) async -> CGImage? = { await shared.image($0, side: $1)?.cgImage }

    private func image(_ persistentID: UInt64, side: Int) -> Image? {
        guard MPMediaLibrary.authorizationStatus() == .authorized,
              let picture = PhoneMusicItems.picture(persistentID, side: side) else { return nil }
        return Self.square(picture, side: side).map { Image(cgImage: $0) }
    }

    /// `picture` scaled to fill a square of `side` pixels, its middle, drawn now (not at the first draw).
    static func square(_ picture: UIImage, side: Int) -> CGImage? {
        let size = picture.size, shorter = min(size.width, size.height), side = CGFloat(side)
        guard shorter > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let w = size.width * side / shorter, h = size.height * side / shorter
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            picture.draw(in: CGRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h))
        }.cgImage
    }
}
