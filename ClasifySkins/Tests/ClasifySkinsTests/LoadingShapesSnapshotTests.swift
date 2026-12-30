import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-337 (Jason 17:01 JST 12-15): on the iPhone, a list and the song panel show row shapes
/// with a light sweep while they load, and the rows arrive top to bottom. Real-size pictures
/// (1x and 2x) of the SE and the Pro Max for Designer 2's MATCH, as
/// `phone-<phone>-cla337-<place>-<state>.png` (2x) and `...-1x.png` in `SNAPSHOT_DIR`, and a
/// frame list of the Songs arrival (`cla337-frames/`).
extension PocketSnapshotTests {
    /// Draws `state` on `phone` at `scale`, with the sweep at `time` and, when the load ended,
    /// the arrival `age` seconds after its end. Saves it when `SNAPSHOT_DIR` is set.
    @discardableResult
    func renderLoading(_ state: AppState, _ phone: Phone, _ file: String, time: Double, age: Double?,
                       scale: Int, save: Bool = true) throws -> NSBitmapImageRep {
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.animationTime, time)
            .environment(\.loadEndAge, age)
            .frame(width: phone.size.width, height: phone.size.height)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = CGFloat(scale)
        let image = try #require(renderer.cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        if save, let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            let url = URL(fileURLWithPath: dir).appendingPathComponent(file)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try png.write(to: url)
        }
        return bitmap
    }

    /// The three places, each loading (`true`) or read.
    func loadingPlaces() -> [(name: String, state: (Bool) -> AppState)] {
        let lib = phoneLibrary()
        func on(_ screens: [Screen]) -> (Bool) -> AppState {
            { loading in
                var s = lib
                s.stack = [Frame(screen: .main)] + screens.map { Frame(screen: $0) }
                s.top.loading = loading
                return s
            }
        }
        return [
            ("songs", on([.tracks(playlist: Playlist.likedSongsID)])),
            ("playlists", on([.playlists])),
            ("panel", on([.coverFlow, .albumPanel(album: "applemusic:album:2")])),
            ("coverflow", on([.coverFlow])),
        ]
    }


    /// CLA-337 part B: Cover Flow draws empty covers in place of "Loading…" on the phone only.

    /// CLA-343: on the phone the strip's key changes when Cover Flow's load ends (so the strip
    /// is built new on its album, with no run from the first album), and with nothing else: not
    /// with the selected album, not with the list (a list change that keeps the middle). The
    /// Mac's key never changes.


    /// The shapes while loading, the arrival, and the rows; and a list read before shows its
    /// rows at once, with no shapes (no flash on a normal open).

    /// CLA-349: Cover Flow loads with two line shapes at the names' place and no "Loading…".
    /// Pictures for the MATCH: SE and Pro Max, White and Blue, 2x and 1x, loading, mid and
    /// read, as `phone-<phone>-cla349-coverflow-<glass>-<state>[-1x].png`; the read pictures
    /// show "Dark Side / Artist 3" (no letter below the baseline). At 2x, in the rendered
    /// pixels, each shape's top and bottom lie within 1 pixel of its real line's capital
    /// letters' top and baseline, and no dark text pixel lies in the name block while loading.
    /// The overlay of the two pictures is `cla349-overlay-<phone>-<glass>.txt`.

    /// The White screen (the phone's default, Jason's): Pro Max, 2x and 1x, Songs loading and
    /// mid, the song panel loading, and Cover Flow loading, mid and read, as
    /// `phone-pro-max-cla337-white-<place>-<state>[-1x].png`.

    /// The Songs arrival frame by frame on the Pro Max (1x): from 0.1 s before the load ends to
    /// 0.5 s after, every 1/60 s, with each row's and the sweep's opacity in `frames.txt`.

    /// The song panel opened on the playing song before its album was read (CLA-257): the
    /// shapes' bar is on row 0 while it loads, and the read selects the song's row (4 here), so
    /// the bar crossfades there as the rows arrive. Frames on the Pro Max (1x), as above.

    /// Cover Flow's arrival frame by frame on the Pro Max (1x), on the White screen, as above: the empty covers fade
    /// out over the real ones in 0.3 s, with the sweep. Opacities in `coverflow.txt`.
}
