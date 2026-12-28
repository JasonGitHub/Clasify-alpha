import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// The three color sets against the numbers of Designer 3's dark-mode-build-spec.md. Mac and White
/// are today's built values, so a view that moves to the palette draws what it drew before.
@MainActor @Suite struct PocketPaletteTests {
    typealias Hex = UInt32

    func color(_ hex: Hex, _ opacity: Double = 1) -> Color { Color(hex: hex, opacity: opacity) }

    func expect(_ fade: PocketPalette.Fade, _ stops: [(Double, Hex)], _ name: Comment) {
        #expect(fade.stops.map(\.location) == stops.map(\.0), name)
        #expect(fade.stops.map(\.color) == stops.map { color($0.1) }, name)
    }

    @Test func coreNamesTheSet() {
        #expect(PocketPalette.set(.blue) == .mac && PocketPalette.set(.white) == .white && PocketPalette.set(.dark) == .dark)
        #expect(EnvironmentValues().pocketPalette == .mac)
    }

    /// White differs from the Mac in the glass only.
    @Test func whiteIsTheMacOnWhiteGlass() {
        expect(PocketPalette.mac.glass, [(0, 0xf4f8fb), (1, 0xd6e2ec)], "mac glass")
        expect(PocketPalette.white.glass, [(0, 0xffffff), (1, 0xf0f1f3)], "white glass")
        var p = PocketPalette.white
        p.glass = PocketPalette.mac.glass
        p.cardOn.glass = PocketPalette.mac.cardOn.glass
        p.cardOff.glass = PocketPalette.mac.cardOff.glass
        p.cardOff.barTrack = PocketPalette.mac.cardOff.barTrack
        #expect(p == .mac)
    }

    /// The Mac's set is what the views drew before the palette: their constants, or the numbers of
    /// the constants that the palette replaced.
    @Test func theMacIsTodaysConstants() {
        let p = PocketPalette.mac
        #expect(p.ink == Pocket.ink && p.detail == Pocket.detail && p.value == Pocket.blue)
        #expect(p.titleBarLine == Pocket.line && p.messageDetail == Pocket.gray && p.setupDetail == color(0x5d6772))
        expect(p.barTrack, Pocket.barTrackStops, "bar")
        #expect(p.quality == color(0x292929) && p.dolby == color(0x1e2227) && p.sun == color(0x1b1f24))
        #expect(p.shapeFirst == ShapeRow.firstColor && p.shapeSecond == ShapeRow.secondColor)
        expect(p.messageMark, [(0, 0xc3cfdc), (1, 0x93a5b9)], "message mark")
        #expect(p.panel == color(0xf4f6f8))
        #expect(p.pill == color(0x788ea8, 0.2) && p.pillEdge == color(0x506680, 0.22))
        #expect(p.coverEdge == nil && p.panelEdge == nil && p.emptyCoverDimTop == nil)
        #expect(p.emptyCoverDimBottom == nil && p.emptyCoverDimNote == nil)
    }

    /// #1473: the letter's box, on the lists and on Cover Flow. White and the Mac have the built
    /// color. Dark has the toast's grey.
    @Test func theLetterBox() {
        #expect(PocketPalette.mac.letterBox == color(0x1c2026, 0.78) && PocketPalette.white.letterBox == color(0x1c2026, 0.78))
        #expect(PocketPalette.dark.letterBox == PocketPalette.dark.toastBox)
        #expect(PocketPalette.dark.letterBox == color(0x545d68, 0.74))
    }

    @Test func darkListsAndMessages() {
        let p = PocketPalette.dark
        expect(p.glass, [(0, 0x22262b), (1, 0x121417)], "glass")
        expect(p.titleBar, [(0, 0x454b53), (1, 0x272b31)], "title bar")
        #expect(p.ink == color(0xf2f4f6) && p.detail == color(0x8b95a0) && p.value == color(0x6db1f5))
        #expect(p.titleBarLine == color(0x3a4149) && p.rowSpeaker == color(0x7fb2ea) && p.scrollBar == color(0x8f99a3))
        #expect(p.markLightEnd == color(0xffffff, 0.16) && p.batteryLight == color(0xffffff, 0.16))
        #expect(p.paneShadow == color(0, 0.7) && p.rowLine == color(0xffffff, 0.05))
        #expect(p.shapeFirst == color(0x434b54) && p.shapeSecond == color(0x31373e) && p.sweep == color(0xffffff, 0.11))
        #expect((p.emptyCoverTop, p.emptyCoverBottom, p.emptyCoverNote) == (0x4b555f, 0x31383f, 0x8f99a3))
        #expect(p.emptyCoverDimTop == 0x34393f && p.emptyCoverDimBottom == 0x272a2e && p.emptyCoverDimNote == 0x626a73)
        expect(p.messageMark, [(0, 0x8391a0), (1, 0x5a6672)], "message mark")
        #expect(p.messageDetail == color(0xb3bbc4) && p.setupDetail == color(0xb3bbc4))
        #expect(p.pill == color(0xffffff, 0.13) && p.pillEdge == color(0xffffff, 0.16))
        #expect(p.spinnerRing == color(0x8f99a3) && p.spinnerArc == color(0xf2f4f6))
        #expect(p.toastBox == color(0x545d68, 0.74))
    }

    @Test func darkNowPlaying() {
        let p = PocketPalette.dark
        #expect(p.nowTitle == color(0xffffff) && p.nowLine == color(0xe4e7ea) && p.nowCount == color(0xc9ced4))
        #expect(p.quality == color(0xc9ced4) && p.dolby == color(0xc9ced4) && p.times == color(0xf2f4f6))
        #expect(p.modeOff == color(0x59626c) && p.modeOn == color(0xc5ccd4) && p.modeDigit == color(0x1b1f24))
        expect(p.barTrack, [
            (0, 0x0b0c0e), (0.04, 0x0b0c0e), (0.09, 0x41464c), (0.28, 0x383c42), (0.5, 0x33373c), (0.54, 0x282b2f),
            (0.74, 0x2b2e33), (0.88, 0x303338), (0.94, 0x2c2f34), (0.97, 0x0e0f11), (1, 0x0e0f11),
        ], "bar")
        #expect(p.barReflectionEmpty == .init(color(0xffffff, 0.08), color(0xffffff, 0)))
        #expect(p.barReflectionFill == .init(color(0x5aaff0, 0.5), color(0x5aaff0, 0.25)))
        #expect(p.coverEdge == color(0xffffff, 0.1) && p.sun == color(0xf2f4f6))
        #expect(p.sliderChosen == color(0xffffff) && p.sliderOther == color(0x8b95a0) && p.sliderName == color(0xe4e7ea))
    }

    @Test func darkCoverFlowAndAbout() {
        let p = PocketPalette.dark
        #expect(p.flowName == color(0xffffff) && p.flowArtist == color(0xc3c9d0) && p.flowEdge == color(0xffffff, 0.1))
        #expect(p.panel == color(0x1d2125) && p.panelLine == color(0xffffff, 0.07) && p.panelEdge == color(0xffffff, 0.14))
        expect(p.panelBar, [(0, 0x66768d), (0.44, 0x4d5d75), (0.56, 0x435269), (1, 0x38475d)], "panel bar")
        #expect(p.panelShadow == color(0, 0.7) && p.panelShadowRadius == 3.5)
        expect(p.aboutName, [(0, 0xffffff), (0.3, 0xdfe4e9), (0.52, 0xa3acb6), (0.7, 0xbcc4cc), (1, 0xf1f4f6)], "name")
        expect(p.aboutLines, [(0, 0xc4cbd2), (0.3, 0xa9b2bb), (0.52, 0x7c8691), (0.7, 0x8f99a3), (1, 0xc9d0d6)], "lines")
        #expect(p.plateBelow == .clear && p.textBelow == .clear)
        #expect(p.plateAbove == color(0, 0.8) && p.textAbove == color(0, 0.8) && p.cappyShadow == color(0, 0.2) && p.darkCappy)
    }

    @Test func darkLockCard() {
        let on = PocketPalette.dark.cardOn, off = PocketPalette.dark.cardOff
        #expect(on.glass == PocketPalette.dark.glass)
        #expect(on.title == color(0xffffff) && on.times == color(0xf2f4f6) && on.line == color(0xe4e7ea) && on.count == color(0xc9ced4))
        #expect(on.barFill == color(0x7fb2ea) && on.barTrack == color(0x969ca8, 0.32))
        expect(off.glass, [(0, 0x0a0b0c), (1, 0x060606)], "always-on glass")
        #expect(off.title == color(0x8c8c8c) && off.times == color(0x8c8c8c) && off.line == color(0x787878) && off.count == color(0x707070))
        #expect(off.barFill == color(0x4b6a8c) && off.barTrack == color(0x303236))
    }

    /// The card's White and Blue sets are what `LockLook` draws today.
    @Test(arguments: [ScreenGlass.blue, .white]) func theCardIsTodaysLook(_ screen: ScreenGlass) {
        let p = PocketPalette.set(screen)
        for (card, look) in [(p.cardOn, LockLook(off: false, screen: screen)), (p.cardOff, LockLook(off: true, screen: screen))] {
            #expect(card.barFill == look.barFill && card.count == look.position)
        }
    }

    /// Settings › Screen › Dark Mode shows its value, as the other rows do.
    @Test func theRowSaysAutoOnOrOff() {
        var s = AppState(platform: .phone)
        for (mode, value) in [(DarkMode.auto, "Auto"), (.on, "On"), (.off, "Off")] {
            s.darkMode = mode
            #expect(Labels.row(.darkMode, on: .settingsGroup(.screen), in: s) == Labels.RowText(label: "Dark Mode", value: value))
        }
    }
}
