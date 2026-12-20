import ClasifyCore
import CoreGraphics
import SwiftUI
import Testing

@testable import ClasifySkins

/// Plan 3 PR 2 (CLA-379, the 153 log: Now Playing reloads covers about 30 times a second). The
/// phone's screens, rendered with an `Artwork` that writes down every cover ID a view asks for:
/// a screen may ask only for covers that `AppState.coversInUse` holds (Rule 1), and with the
/// cover loader's real caches no cover may load twice while a screen stands still.
///
/// It was RED before plan 3 PR 3 in two steps: Now Playing reached by the cover's flight keeps
/// `PocketCoverFlow` as the screen, so the strip under it still asks its covers, and those were
/// not in use. Large covers with 1200 px addresses (5.76 MB each, as
/// the 152 log showed) do not fit the 20 MB large cache 4 at a time, so they load again and again.
@MainActor @Suite struct CoverAskTests {
    /// The steps that fail today. Empty since plan 3 PR 3: Now Playing reached by the flight holds
    /// Cover Flow's covers (`AppState.coverFlowHeldFrame`), so every step must pass.
    static let failsToday: Set<String> = []

    /// Twenty albums, one song each. Song `t<i>` has the small cover "c<i>" (300 px) and the large
    /// cover "L<i>" (a 1200 px address). Album 10's song plays.
    static func library() -> AppState {
        var s = sampleState(platform: .phone)
        s.service = .appleMusic; s.words = .appleMusic
        let tracks = (0..<20).map { i in
            Track(id: "t\(i)", title: "Song \(i)", artist: "Artist \(i)", duration: 200, coverID: "c\(i)",
                  album: Album(id: "applemusic:album:\(i)", name: "Album " + (i < 10 ? "0" : "") + "\(i)", artist: "Artist \(i)"),
                  largeCoverID: "L\(i)")
        }
        s.library.removeAll { $0.id.hasPrefix("spotify:playlist:") }
        s.library[0].tracks = tracks
        s.library.append(Playlist(id: Playlist.libraryID, name: "", tracks: tracks))
        s.loadedTracks = [Playlist.likedSongsID, Playlist.libraryID]
        s.playlistsLoaded = true
        s.current = TrackRef(playlist: playing, track: "t10")
        s.isPlaying = true
        s.t = 61
        s.artRow = .nowPlaying
        s.refreshArt()
        return s
    }

    static let playing = "applemusic:album:10"

    /// The walk: each step is a screen at rest.
    static func walk() throws -> [(name: String, state: AppState, time: Double)] {
        let base = library()
        let sel = try #require(base.coverFlowAlbums.firstIndex { $0.id == playing })
        var flow = Frame(screen: .coverFlow)
        flow.sel = sel
        let main = Frame(screen: .main), panel = Frame(screen: .albumPanel(album: playing)), now = Frame(screen: .now)
        func at(_ frames: [Frame]) -> AppState {
            var s = base
            s.stack = frames
            return s
        }
        // A glide: a finger holds the strip half way between two covers (CTO point 1).
        var glide = at([main, flow])
        glide.flowGesture = .drag(start: Double(sel) - 0.5, travel: 0)
        // The first run while its covers ride in (FirstMusicSnapshotTests' path, ready at 104.5).
        let firstRun = FirstMusicSnapshotTests().allowed(ready: 104.5)
        #expect(firstRun.top.screen == .yourMusic && firstRun.firstRun.holdsCovers(at: 105))
        let steps: [(name: String, state: AppState, time: Double)] = [
            ("main menu", at([main]), 1),
            ("playlists", at([main, Frame(screen: .playlists)]), 1),
            ("now playing", at([main, now]), 1),
            ("cover flow", at([main, flow]), 1),
            ("song panel", at([main, flow, panel]), 1),
            ("now playing over the covers", at([main, flow, now]), 1),
            ("now playing over the song panel", at([main, flow, panel, now]), 1),
            ("pay", {
                var s = at([main, Frame(screen: .pay)])
                s.payTrack = s.library[0].tracks[5]
                return s
            }(), 1),
            ("cover flow glide", glide, 1),
            ("first run", firstRun, 105),
            ("first run later", firstRun, 107),
        ]
        // The flight steps are what they say.
        #expect(steps[5].state.nowOverCovers)
        #expect(steps[6].state.nowOverPanel)
        return steps
    }

    @MainActor final class AskLog {
        var asked: Set<String> = []
    }

    static func cover() -> CGImage? {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let c = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.setFillColor(CGColor(srgbRed: 0.85, green: 0.35, blue: 0.2, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        return c.makeImage()
    }

    /// The cover IDs the phone's screen asks for in `state` at the skins' time `time` (the Pro Max size).
    static func asks(_ state: AppState, at time: Double) throws -> Set<String> {
        let log = AskLog(), image = try #require(cover())
        let art = Artwork { id in
            log.asked.insert(id)
            return image
        }
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0))
            .environment(\.artwork, art)
            .environment(\.animationTime, time)
            // The phone's 3x, whatever the runner's display (Codex on #1125): the strip picks large
            // covers from the pixels it draws (`CoverSize.ids`), so at 1x it would ask only small ones.
            .environment(\.displayScale, 3)
            .frame(width: 440, height: 956)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = 3
        _ = try #require(renderer.cgImage)
        return log.asked
    }

    /// Records a failure, as a known issue on the steps that fail today.
    static func check(_ step: String, _ ok: Bool, _ what: String) {
        if failsToday.contains(step) {
            withKnownIssue("153 loop: the strip under Now Playing asks covers that are not in use (plan 3 PR 3)") {
                #expect(ok, "\(step): \(what)")
            }
        } else {
            #expect(ok, "\(step): \(what)")
        }
    }

    /// Rule 1: a screen asks only for covers in use.
    @Test func eachScreenAsksOnlyForCoversInUse() throws {
        for (name, state, time) in try Self.walk() {
            let asked = try Self.asks(state, at: time), inUse = state.coversInUse(large: true, now: time)
            if name.contains("cover flow") || name.contains("now playing") || name == "pay" || name == "first run" {
                #expect(!asked.isEmpty, "\(name): no cover asked, so this test sees nothing")
            }
            let extra = asked.subtracting(inUse)
            Self.check(name, extra.isEmpty, "asked but not in use: \(extra.sorted())")
        }
    }

    /// The cover loader's memory, as `ArtworkLoader` keeps it: covers in use in `kept`, every
    /// loaded cover in the real `CoverCaches` (the phone: 80 MB small, 20 MB large). Costs from
    /// the address size: a large "L" cover 1200 px (5.76 MB), a small one 300 px (0.36 MB).
    @MainActor final class ModelLoader {
        final class Image {}
        let caches = CoverCaches<Image>(phone: true)
        var kept: [String: Image] = [:]
        var loads: [String: Int] = [:]

        /// One frame: the screen asks for `asked` while `inUse` is held.
        func frame(asked: [String], inUse: Set<String>) {
            kept = kept.filter { inUse.contains($0.key) }
            for id in asked {
                if let image = caches.object(id), kept[id] == nil {
                    if inUse.contains(id) { kept[id] = image }
                    continue
                }
                guard kept[id] == nil else { continue }
                loads[id, default: 0] += 1
                let image = Image(), side = id.hasPrefix("L") ? 1200 : 300
                caches.store(image, key: id, width: side, height: side, cost: side * side * 4)
                if inUse.contains(id) { kept[id] = image }
            }
        }
    }

    /// No cover loads twice while a screen stands still for 30 frames (the walk in order, so a
    /// step starts with what the step before it left in memory).
    @Test func noCoverLoadsTwiceWhileAScreenStandsStill() throws {
        let loader = ModelLoader()
        for (name, state, time) in try Self.walk() {
            let asked = try Self.asks(state, at: time).sorted(), inUse = state.coversInUse(large: true, now: time)
            loader.loads = [:]
            for _ in 0..<30 { loader.frame(asked: asked, inUse: inUse) }
            let twice = loader.loads.filter { $0.value > 1 }
            Self.check(name, twice.isEmpty, "loaded again: \(twice.sorted { $0.key < $1.key }.map { "\($0.key) x\($0.value)" })")
        }
    }
}
