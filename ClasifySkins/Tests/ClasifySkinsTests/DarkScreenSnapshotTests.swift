import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-226 (Jason 21:31 JST 12-14): Keep Screen On's dark state on the iPhone. The screen, and
/// only the screen, through the lock card's formula (`LockDim`). Real-size pictures (2x and 1x)
/// of the SE and the Pro Max for Designer 2's MATCH: `phone-<phone>-cla226-dark-<screen>-<white|blue>.png`.
extension PocketSnapshotTests {
    /// The phone's library with a long title, so Now Playing's title scrolls.
    func darkLibrary(_ glass: ScreenGlass) -> AppState {
        var s = phoneLibrary()
        s.screenGlass = glass
        s.library[0].tracks[1].title = "A Very Long Song Title That Does Not Fit On One Line"
        s.current = TrackRef(playlist: s.library[0].id, track: s.library[0].tracks[1].id)
        s.isPlaying = true
        s.t = 42
        return s
    }

    /// As `renderPhone`, with no check that the screen is lit: here it is dark.
    func renderDark(_ state: AppState, _ phone: Phone, _ name: String, artwork: Artwork) throws -> Snapshot {
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.artwork, artwork)
            .environment(\.animationTime, 1)
            .frame(width: phone.size.width, height: phone.size.height)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = CGFloat(Snapshot.scale)
        let image = try #require(renderer.cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("phone-\(phone.name)-\(name).png"))
        }
        return Snapshot(bitmap: bitmap)
    }

    /// The screens Jason asked about: Now Playing, a menu, a list, Cover Flow and its song panel.
    func darkScreens(_ s: AppState) -> [(String, [Screen], Int)] {
        [("now", [.now], 0), ("main", [], 1), ("list", [.playlists, .tracks(playlist: s.library[0].id)], 1),
         ("cover-flow", [.coverFlow], 2), ("cover-flow-panel", [.coverFlow, .albumPanel(album: "applemusic:album:1")], 0)]
    }

    /// Each screen drawn dark is the lit screen through the formula, pixel by pixel: the copy
    /// that `ImageRenderer` draws for the dark look is the same picture as the screen in the
    /// phone. The body and the wheel do not change.
    @Test func theDarkScreenIsTheLitScreenThroughTheFormula() throws {
        let cover = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let art = Artwork { _ in cover }
        for phone in Self.phones where phone.name != "16" {
            let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
            for glass in [ScreenGlass.white, .blue] {
                let base = darkLibrary(glass)
                for (name, screens, sel) in darkScreens(base) {
                    var lit = base
                    lit.stack = [Frame(screen: .main)] + screens.map { Frame(screen: $0) }
                    lit.top.sel = sel
                    var dark = lit
                    dark.backlightDark = true
                    let tag = "cla226-dark-\(name)-\(glass.rawValue.lowercased())"
                    let a = try renderPhone(lit, phone, "cla226-lit-\(name)-\(glass.rawValue.lowercased())", artwork: art)
                    let b = try renderDark(dark, phone, tag, artwork: art)
                    try savePhone1x(dark, phone, tag, artwork: art)
                    var checked = 0, off = 0, worst = 0
                    let screen = look.screen.insetBy(dx: 1, dy: 1)
                    for y in stride(from: Int(screen.minY), to: Int(screen.maxY), by: 3) {
                        for x in stride(from: Int(screen.minX), to: Int(screen.maxX), by: 3) {
                            let l = a.rgb(x, y), d = b.rgb(x, y)
                            let want = (Int(LockDim.table[l.r]), Int(LockDim.table[l.g]), Int(LockDim.table[l.b]))
                            let gap = max(abs(d.r - want.0), abs(d.g - want.1), abs(d.b - want.2))
                            checked += 1
                            worst = max(worst, gap)
                            if gap > 3 { off += 1 }
                        }
                    }
                    // Scrolling text and resampling may move a few edge pixels; the rest match.
                    #expect(Double(off) / Double(checked) < 0.01, "\(phone.name) \(tag): \(off) of \(checked) off, worst \(worst)")
                    // The body beside the screen and the wheel do not change.
                    for (x, y) in [(2, Int(look.screen.midY)), (Int(look.wheel.midX), Int(look.wheel.midY)),
                                   (Int(look.wheel.minX) + 6, Int(look.wheel.midY))] {
                        #expect(a.rgb(x, y) == b.rgb(x, y), "\(phone.name) \(tag): body at \(x), \(y)")
                    }
                }
            }
        }
    }

    /// The dark copy's cost at the Pro Max's real scale (3x): drawing the screen again and the
    /// formula's pass. It runs once a second while dark, never on a touch.
    @Test func theDarkCopyCostIsMeasured() throws {
        let phone = try #require(Self.phones.first { $0.name == "pro-max" })
        let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
        var s = darkLibrary(.white)
        s.stack = [Frame(screen: .main), Frame(screen: .now)]
        var env = EnvironmentValues()
        env.pocketMeasures = .phone
        let screen = PocketScreen(state: s, input: { _ in }, bezel: false)
        var times: [Double] = []
        for _ in 0..<5 {
            let start = ContinuousClock.now
            let image = DarkScreen<PocketScreen>.dimmed(screen, env, size: look.screen.size, scale: 3)
            let took = ContinuousClock.now - start
            #expect(image?.width == Int(look.screen.width * 3))
            times.append(Double(took.components.attoseconds) / 1e15 + Double(took.components.seconds) * 1000)
        }
        let median = times.sorted()[2]
        print("CLA-226 dark copy, Pro Max 3x: median \(String(format: "%.1f", median)) ms of \(times.map { String(format: "%.1f", $0) })")
        #expect(median < 1000)
    }
}
