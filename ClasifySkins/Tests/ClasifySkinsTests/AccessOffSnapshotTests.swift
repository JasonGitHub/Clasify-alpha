import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-407 (Jason 23:12 JST 12-26; Designer 3's dark-mode-build-spec.md, "Access is off"): the
/// iPhone's front screen is the full "Can't reach Apple Music" message with a grey button.
/// Pictures for the MATCH at 3x: `access-off-<phone>-<white or dark>.png`.
extension PocketSnapshotTests {
    /// The phone after a "Don't Allow": signed out, so no song plays.
    func accessOffPhone() -> AppState {
        darkModePhone {
            $0.signedIn = false; $0.current = nil; $0.isPlaying = false
            $0.battery = Battery(level: 0.8, charging: false, onPower: false)
            $0.stack = [Frame(screen: .accessOff)]
        }
    }

    func drawn(_ view: some View, scale: CGFloat) throws -> CGImage {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        return try #require(renderer.cgImage)
    }

    /// The mark, its reflection and the line are the built ones: with the button the same pixels sit
    /// 26 points higher, half of the button's 22 + 30.
    @Test func theButtonMovesTheMarkAndTheLineUpAndChangesNothingInThem() throws {
        let line = "Apple Music access is off"
        func column(_ button: String?) throws -> CGImage {
            try drawn(MessageMarkView(mark: .init(kind: .cloud, line: line, button: button), half: false, label: "")
                .frame(width: 300, height: 300).background(Color.white), scale: 4)
        }
        // The column with no button is 63 + 24 + 16 high, so it starts at 98.5.
        func part(_ image: CGImage, up: CGFloat) throws -> [UInt8] {
            let cut = try #require(image.cropping(to: CGRect(x: 0, y: (98.5 - up) * 4, width: 1200, height: 103 * 4)))
            return try #require(K3DRimTests.rgba(cut, cut.width, cut.height))
        }
        let with = try part(column("Open Settings"), up: 26), without = try part(column(nil), up: 0)
        #expect(PixelDiff.count(with, without, over: 2) == 0)
    }

    /// The button by the spec's numbers, on each look's glass: 30 high, 18 at each side, bold 12.
    @Test func theButtonIsTheSpecs() throws {
        let looks: [(PocketPalette, UInt32, Color, Color, UInt32)] = [
            (.white, 0xf6f7f8, Color(hex: 0x788ea8, opacity: 0.2), Color(hex: 0x506680, opacity: 0.22), 0x1b1f24),
            (.dark, 0x1a1d21, Color(hex: 0xffffff, opacity: 0.13), Color(hex: 0xffffff, opacity: 0.16), 0xf2f4f6),
        ]
        for (palette, glass, fill, edge, ink) in looks {
            let pill = try drawn(MessagePill(title: "Open Settings").environment(\.pocketPalette, palette)
                .background(Color(hex: glass)), scale: 4)
            let want = try drawn(Text("Open Settings").font(.helvetica(12, bold: true)).foregroundStyle(Color(hex: ink)).fixedSize()
                .padding(.horizontal, 18).frame(height: 30)
                .background(Capsule().fill(fill)).overlay(Capsule().strokeBorder(edge, lineWidth: 0.5))
                .background(Color(hex: glass)), scale: 4)
            #expect(pill.height == 120 && pill.width == want.width && want.height == 120)
            let a = try #require(K3DRimTests.rgba(pill, pill.width, pill.height))
            let b = try #require(K3DRimTests.rgba(want, want.width, want.height))
            #expect(PixelDiff.worst(a, b) <= 1)
        }
    }

    /// On the phone: the line reads in both looks, the button is where the centered group puts it,
    /// and the title bar's right end (battery, no play mark) is that of the "Can't reach" screen.
    @Test func accessIsOffFillsThePhonesScreen() throws {
        let words = try drawn(Text("Open Settings").font(.helvetica(12, bold: true)).fixedSize(), scale: 4)
        let pillLeft = 150 - (CGFloat(words.width) / 4 + 36) / 2
        for phone in Self.buildPhones where phone.name != "16" {  // the SE, the Pro Max and the Duo's front
            let state = shaped(accessOffPhone(), phone), look = buildLook(phone)
            #expect(Labels.playMark(in: state) == nil)
            var reach = state
            reach.stack = [Frame(screen: .main), Frame(screen: .tracks(playlist: Playlist.songsID))]
            reach.top.error = true
            let height = (state.phoneScreen == .short ? PocketMeasures.phone43 : .phone).screenHeight
            let top = 19 + (height - 19 - 155) / 2  // the group: 63 + 24 + 16 + 22 + 30
            for (name, system) in [("white", ColorScheme.light), ("dark", .dark)] {
                let shot = try darkModeShot(state, phone, system: system)
                if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
                    try #require(shot.representation(using: .png, properties: [:]))
                        .write(to: URL(fileURLWithPath: dir).appendingPathComponent("access-off-\(phone.name)-\(name).png"))
                }
                /// The brightness at a point of the screen, in its units.
                func light(_ x: CGFloat, _ y: CGFloat) -> CGFloat {
                    shot.colorAt(x: Int((look.screen.minX + x * look.scale) * 3), y: Int((look.screen.minY + y * look.scale) * 3))?
                        .usingColorSpace(.sRGB)?.brightnessComponent ?? -1
                }
                let line = stride(from: top + 88, to: top + 102, by: 0.25).flatMap { y in
                    stride(from: CGFloat(90), to: 210, by: 0.25).map { light($0, y) }
                }
                if system == .dark { #expect(line.max()! > 0.9) } else { #expect(line.min()! < 0.25) }
                // Over the button's straight top and bottom edges: glass outside, the button inside.
                let x = pillLeft + 16, pill = top + 125
                for (y, inside) in [(pill - 2, false), (pill + 3, true), (pill + 27, true), (pill + 32, false)] {
                    let step = abs(light(x, y) - light(pillLeft - 10, y))
                    #expect(inside ? step > 0.04 : step < 0.02, "\(phone.name) \(name) at \(y): \(step)")
                }
                let other = try darkModeShot(reach, phone, system: system)
                let end = CGRect(x: (look.screen.minX + 200 * look.scale) * 3, y: (look.screen.minY + look.scale) * 3,
                                 width: 98 * look.scale * 3, height: 16 * look.scale * 3).integral
                let a = try #require(shot.cgImage?.cropping(to: end)), b = try #require(other.cgImage?.cropping(to: end))
                let ours = try #require(K3DRimTests.rgba(a, a.width, a.height)), theirs = try #require(K3DRimTests.rgba(b, b.width, b.height))
                #expect(PixelDiff.worst(ours, theirs) == 0)
            }
        }
    }
}

extension InnerStatesTests {
    /// CLA-407 changes the front screen only. The Duo's inner screen shows `InnerMessageLook` with
    /// its own words (not `Labels`): the whole picture is that view on the neutral background, so
    /// the front's cloud, grey button or title bar can never show there.
    @Test func theInnerAccessOffKeepsItsOwnWordsAndView() throws {
        let state = Self.accessOff()
        #expect(state.innerShows && state.innerLook == .accessOff)  // `PocketSkin` draws the inner screen, not the front's
        let message = InnerMessage(mark: .notes, title: "Access Is Off", line: "Turn it on in Settings.",
                                   button: "Open Settings", action: .openSettings)
        #expect(InnerStates.message(state.innerLook) == message)
        for size in [Self.duo, Self.side] {
            let inner = InnerAlbumFrame(state: state, place: 4, size: size, scrolls: false, lightTime: 0)
                .environment(\.artwork, InnerAlbumScreenSnapshotTests.art)
            let want = ZStack(alignment: .topLeading) {
                InnerStateBackdrop().frame(width: size.width, height: size.height)
                InnerMessageLook(message: message, layout: InnerLayout(width: size.width, height: size.height))
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading).clipped()
            let a = try PocketSnapshotTests().drawn(inner, scale: 2), b = try PocketSnapshotTests().drawn(want, scale: 2)
            let ours = try #require(K3DRimTests.rgba(a, a.width, a.height)), built = try #require(K3DRimTests.rgba(b, b.width, b.height))
            #expect(ours.count == built.count && PixelDiff.worst(ours, built) <= 1, "\(size)")
        }
    }
}
