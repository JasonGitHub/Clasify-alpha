import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-305 (Jason 14:19 JST 12-14, "12 together"): on the iPhone, Now Playing's cover and text
/// move 6 units down and its bottom row 6 units up. Real-size pictures (1x and 2x) of the SE and
/// the Pro Max for the MATCH: the time bar, the volume bar, the scrub bar, the shuffle slider
/// and the landing of the song panel's cover flight. The PNGs go to `SNAPSHOT_DIR` as
/// `phone-<phone>-cla305-<state>.png` (2x) and `...-1x.png`.
extension PocketSnapshotTests {
    /// Saves `state` on `phone` at 1x, the phone's real points.
    func savePhone1x(_ state: AppState, _ phone: Phone, _ name: String, artwork: Artwork = .none) throws {
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.artwork, artwork)
            .environment(\.animationTime, 1)
            .frame(width: phone.size.width, height: phone.size.height)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        #expect(image.width == Int(phone.size.width) && image.height == Int(phone.size.height))
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("phone-\(phone.name)-\(name)-1x.png"))
        }
    }

    @Test func nowPlayingContentAndBottomRowAre12Closer() throws {
        let m = PocketMeasures.phone
        #expect(m.nowCoverTop == 24 && m.nowTextTops == [57.3, 76.3, 92.6, 127.7] && m.nowRowLift == 6)
        #expect(PocketMeasures().nowRowLift == 0 && PocketMeasures().nowCoverTop == 14.6)  // the Mac keeps its place

        var base = phoneLibrary()
        base.stack = [Frame(screen: .main), Frame(screen: .now)]
        base.t = 200 * 0.35
        var volume = base
        volume.overlayUntil = 1
        volume.volume = 60
        var scrub = base, shuffle = base
        scrub.nowMode = .scrub
        shuffle.nowMode = .shuffle
        shuffle.shuffle = true
        let states = [("time", base), ("volume", volume), ("scrub", scrub), ("shuffle", shuffle)]

        let cover = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let art = Artwork { _ in cover }
        let landed = justLanded(platform: .phone)

        for name in ["se", "pro-max"] {
            let phone = try #require(Self.phones.first { $0.name == name })
            let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: m.screenHeight)
            /// A point on the phone from screen units (y from the screen's top, title bar included).
            func at(_ x: CGFloat, _ y: CGFloat) -> (Int, Int) {
                (Int((look.screen.minX + x * look.scale).rounded()), Int((look.screen.minY + y * look.scale).rounded()))
            }
            // The bottom row's bars center 13.6 + 6 + 11 units above the screen's bottom.
            let barY = m.screenHeight - 13.6 - m.nowRowLift - 11
            var shots: [String: Snapshot] = [:]
            for (state, s) in states {
                shots[state] = try renderPhone(s, phone, "cla305-\(state)")
                try savePhone1x(s, phone, "cla305-\(state)")
            }
            // The time bar's fill is on the new line, and nothing blue 9 units over it.
            let time = try #require(shots["time"])
            let fill = at(PocketNowPlaying.barLeft + 10, barY), over = at(PocketNowPlaying.barLeft + 10, barY - 9)
            #expect(time.isBlue(fill.0, fill.1), "\(name): time bar fill at its new line")
            #expect(!time.isBlue(over.0, over.1), "\(name): nothing blue over the time bar")
            // The shuffle slider's knob (on Songs, the right end) is level with the time bar.
            let slider = try #require(shots["shuffle"])
            let knob = at(PocketNowPlaying.barLeft + PocketNowPlaying.barWidth - 2, barY)
            let overKnob = at(PocketNowPlaying.barLeft + PocketNowPlaying.barWidth - 2, barY - 10)
            #expect(slider.isBlue(knob.0, knob.1), "\(name): knob level with the time bar")
            #expect(!slider.isBlue(overKnob.0, overKnob.1), "\(name): nothing blue over the knob")

            // The flight's landing: the cover lands at its new top.
            let shot = try renderPhone(landed, phone, "cla305-flight-landed", artwork: art)
            try savePhone1x(landed, phone, "cla305-flight-landed", artwork: art)
            let mid = m.nowCoverLeft + m.nowCoverSide / 2
            let inside = at(mid, 19 + m.nowCoverTop + 12), above = at(mid, 19 + m.nowCoverTop - 3)
            let c = shot.rgb(inside.0, inside.1), a = shot.rgb(above.0, above.1)
            #expect(c.r > 180 && c.b < 120, "\(name): the cover under its new top \(c)")
            #expect(!(a.r > 180 && a.b < 120), "\(name): no cover 3 units over its new top \(a)")
        }
    }
}
