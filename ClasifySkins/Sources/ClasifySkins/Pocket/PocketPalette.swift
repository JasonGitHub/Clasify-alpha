import ClasifyCore
import SwiftUI

/// The colors of the Pocket screens, in three sets: `mac` (Blue, the default), `white` and `dark`
/// (the iPhone's Dark Mode, Designer 3's dark-mode-build-spec.md, Jason's build OK 20:59 JST 12-26).
/// Core picks the set (`AppState.screenLook`); a view only reads
/// `@Environment(\.pocketPalette) private var palette` and draws `palette.ink`.
/// Colors that are the same in all three (the blue selection, the blue bar fill, the battery's
/// green) are not here.
struct PocketPalette: Equatable, Sendable {
    /// A gradient from top to bottom.
    struct Fade: Equatable, Sendable {
        struct Stop: Equatable, Sendable {
            var color: Color, location: Double
        }
        var stops: [Stop]

        init(_ stops: [(Double, Color)]) { self.stops = stops.map { Stop(color: $0.1, location: $0.0) } }
        /// Two colors, at the top and at the bottom.
        init(_ top: Color, _ bottom: Color) { self.init([(0, top), (1, bottom)]) }
        init(hex stops: [(Double, UInt32)]) { self.init(stops.map { ($0.0, Color(hex: $0.1)) }) }

        var top: Color { stops.first?.color ?? .clear }
        var bottom: Color { stops.last?.color ?? .clear }
        var gradient: Gradient { Gradient(stops: stops.map { .init(color: $0.color, location: $0.location) }) }
        /// What a view draws.
        var fill: LinearGradient { LinearGradient(gradient: gradient, startPoint: .top, endPoint: .bottom) }
    }

    // MARK: Lists, title bar, marks

    /// The screens' glass, and the left pane of the half screens.
    var glass: Fade
    /// Rows, title bar, messages, the song panel's rows.
    var ink: Color
    /// A two-line row's second line.
    var detail: Color
    /// A setting's value.
    var value: Color
    /// CLA-408: the thin line around a color's circle (white on the selected row).
    var swatchLine: Color
    var titleBar: Fade
    var titleBarLine: Color
    /// The white light under the lower edge of the play mark and the offline mark: its color at
    /// 0.78 and at 1. (The dark shade over their upper edge is the same in all sets.)
    var markLightMiddle: Color, markLightEnd: Color
    /// CLA-455: the hold padlock's bow and body.
    var holdShackle: Fade, holdBody: Fade
    /// The white light under the battery, at 1.
    var batteryLight: Color
    var paneShadow: Color
    /// The line between two-line rows.
    var rowLine: Color
    /// The speaker of the playing song's row.
    var rowSpeaker: Color
    /// Every scroll bar: lists, song panel, About.
    var scrollBar: Color
    /// #1473: the box of the big letter on Artists, Albums, Songs and Cover Flow. In Dark it is the
    /// toast's grey (Jason, 00:17 JST 12-29).
    var letterBox: Color

    // MARK: Now Playing and Brightness

    var nowTitle: Color
    /// The artist and the list.
    var nowLine: Color
    var nowCount: Color
    /// The quality mark: the wave and its words. `dolby`: the Dolby logos.
    var quality: Color, dolby: Color
    /// The times, and the two speakers of the volume bar.
    var times: Color
    /// Shuffle and repeat, and the "1" on Repeat One.
    var modeOff: Color, modeOn: Color, modeDigit: Color
    /// The empty part of the bars.
    var barTrack: Fade
    /// The bars' reflection, under the empty part and under the blue part, before its fade-out mask.
    var barReflectionEmpty: Fade, barReflectionFill: Fade
    /// A line inside the edge of a cover on Now Playing, and of a cover that flies or turns, the
    /// whole way. Nil on Mac and White: draw what is built. Not on the lock screen card.
    var coverEdge: Color?
    static let coverEdgeWidth: CGFloat = 0.6
    /// The shuffle and repeat slider: the chosen word, the other words, its name.
    var sliderChosen: Color, sliderOther: Color, sliderName: Color
    /// The two suns of Brightness.
    var sun: Color

    // MARK: Cover Flow and the song panel

    var flowName: Color, flowArtist: Color
    /// The 0.5 pt line on a cover. (A turned cover's thin side stays black 12 % in all sets.)
    var flowEdge: Color
    /// The song panel's face.
    var panel: Color
    /// Its top bar. `panelBar.bottom` is also the color under the bar.
    var panelBar: Fade
    /// The line under a song. On the selected blue row it stays black 6 % in all sets.
    var panelLine: Color
    /// A line around the panel, just outside its edge, `panelEdgeWidth` wide. Nil on Mac and White:
    /// draw nothing.
    var panelEdge: Color?
    static let panelEdgeWidth: CGFloat = 0.5
    /// The panel's shadow: its color, and its SwiftUI radius (half the spec's blur).
    var panelShadow: Color, panelShadowRadius: CGFloat

    // MARK: About

    var aboutName: Fade
    /// The small lines: the signature, the rows and the legal text.
    var aboutLines: Fade
    /// The engraving: the line 1 pt under, and the line 0.5 pt over. `plate`: the name and the
    /// signature; `text`: the legal text and the founder's gold line (its gold is the same in all sets).
    var plateBelow: Color, plateAbove: Color
    var textBelow: Color, textAbove: Color
    /// The middle of the shadow under Cappy; it fades to the same color at 0 %.
    var cappyShadow: Color
    /// #1460: Cappy's pictures for the dark screen (`PocketAbout.darkPoses`).
    var darkCappy: Bool

    // MARK: Loading, messages, toast

    /// The grey shapes. On the blue row they stay white 80 % and 50 %.
    var shapeFirst: Color, shapeSecond: Color
    /// The light sweep's middle; its ends are clear white.
    var sweep: Color
    /// The empty cover (also a song with no cover) and the note on it, as hex values for `LockDim`.
    var emptyCoverTop: UInt32, emptyCoverBottom: UInt32, emptyCoverNote: UInt32
    /// The same on the Always-On card. Nil on Mac and White: `LockDim.color` of the three above.
    var emptyCoverDimTop: UInt32?, emptyCoverDimBottom: UInt32?, emptyCoverDimNote: UInt32?
    /// A message's mark (note, cloud).
    var messageMark: Fade
    /// A message's second line, and the license text.
    var messageDetail: Color
    /// A message's button (CLA-407): its glass and its hairline edge. Its words are `ink`.
    var pill: Color, pillEdge: Color
    /// The line under the headline of "Access is off" and the login, and the note at the bottom.
    var setupDetail: Color
    var spinnerRing: Color, spinnerArc: Color
    /// The toast's box over its blur; the hint tips use it too. The toast's words stay white.
    var toastBox: Color

    // MARK: The lock screen card

    /// The card's screen: `on`, and `off` for Always-On.
    struct Card: Equatable, Sendable {
        var glass: Fade
        var title: Color
        /// The artist and the album.
        var line: Color
        var count: Color, times: Color
        var barFill: Color
        /// The still bar only.
        var barTrack: Color
    }
    var cardOn: Card, cardOff: Card

    static func set(_ look: ScreenGlass) -> PocketPalette {
        switch look {
        case .blue: mac
        case .white: white
        case .dark: dark
        }
    }
}

// MARK: - The three sets

extension PocketPalette {
    /// The Mac's Blue: today's built values.
    static let mac = PocketPalette(
        glass: Fade(Color(hex: 0xf4f8fb), Color(hex: 0xd6e2ec)),
        ink: Color(hex: 0x1b1f24),
        detail: Color(hex: 0x9ba3ad),
        value: Color(hex: 0x1f6fd1),
        swatchLine: Color(hex: 0x000000, opacity: 0.3),
        titleBar: Fade(Color(hex: 0xffffff), Color(hex: 0xc9d2db)),
        titleBarLine: Color(hex: 0x8f99a3),
        markLightMiddle: Color(hex: 0xffffff, opacity: 0.5), markLightEnd: Color(hex: 0xffffff, opacity: 0.95),
        holdShackle: Fade(hex: [(0, 0x6a7284), (1, 0x4a5264)]),
        holdBody: Fade(hex: [(0, 0x4d5567), (0.55, 0x363e50), (1, 0x1d2436)]),
        batteryLight: Color(hex: 0xffffff, opacity: 0.85),
        paneShadow: Color(hex: 0x000000, opacity: 0.4),
        rowLine: Color(hex: 0x000000, opacity: 0.02),
        rowSpeaker: Color(hex: 0x6993c5),
        scrollBar: Color(hex: 0x5d6772),
        letterBox: Color(hex: 0x1c2026, opacity: 0.78),
        nowTitle: Color(hex: 0x000000),
        nowLine: Color(hex: 0x1e1e1e),
        nowCount: Color(hex: 0x292929),
        quality: Color(hex: 0x292929), dolby: Color(hex: 0x1e2227),
        times: Color(hex: 0x000000),
        modeOff: Color(hex: 0xb4bcc5), modeOn: Color(hex: 0x4f5965), modeDigit: Color(hex: 0xffffff),
        barTrack: Fade(hex: [
            (0, 0xd9dadc), (0.04, 0xd9dadc), (0.09, 0xfefefe), (0.28, 0xf4f4f5), (0.5, 0xf0f0f1), (0.54, 0xe5e5e7),
            (0.74, 0xe8e8ea), (0.88, 0xededef), (0.94, 0xe9e9eb), (0.97, 0xd8d9db), (1, 0xd8d9db),
        ]),
        barReflectionEmpty: Fade(Color(hex: 0xffffff, opacity: 0.55), Color(hex: 0xffffff, opacity: 0)),
        barReflectionFill: Fade(hex: [(0, 0xb4ecf8), (0.18, 0xc9f5ff), (1, 0xd3f3fe)]),
        coverEdge: nil,
        sliderChosen: Color(hex: 0x000000), sliderOther: Color(hex: 0x8a9099), sliderName: Color(hex: 0x1e1e1e),
        sun: Color(hex: 0x1b1f24),
        flowName: Color(hex: 0x000000), flowArtist: Color(hex: 0x1b1f24),
        flowEdge: Color(hex: 0x000000, opacity: 0.12),
        panel: Color(hex: 0xf4f6f8),
        panelBar: Fade(hex: [(0, 0xb0bccd), (0.44, 0x8a9db6), (0.56, 0x7d92ae), (1, 0x6d84a2)]),
        panelLine: Color(hex: 0x000000, opacity: 0.06),
        panelEdge: nil,
        panelShadow: Color(hex: 0x000000, opacity: 0.34), panelShadowRadius: 2,
        aboutName: steel([0x7d8892, 0x5a646e, 0x262c33, 0x3c444d, 0x8f99a3]),
        aboutLines: steel([0x9aa4ae, 0x76808a, 0x46505a, 0x5a646e, 0xa7b1bb]),
        plateBelow: Color(hex: 0xffffff, opacity: 0.9), plateAbove: Color(hex: 0x000000, opacity: 0.18),
        textBelow: Color(hex: 0xffffff, opacity: 0.85), textAbove: Color(hex: 0x000000, opacity: 0.12),
        cappyShadow: Color(hex: 0x1b1f24, opacity: 0.2), darkCappy: false,
        shapeFirst: Color(hex: 0xcfd8e2), shapeSecond: Color(hex: 0xe1e7ee),
        sweep: Color(hex: 0xffffff, opacity: 0.65),
        emptyCoverTop: 0xd5dee8, emptyCoverBottom: 0xa9b8c8, emptyCoverNote: 0xffffff,
        messageMark: Fade(Color(hex: 0xc3cfdc), Color(hex: 0x93a5b9)),
        messageDetail: Color(hex: 0x3d454e),
        pill: Color(hex: 0x788ea8, opacity: 0.2), pillEdge: Color(hex: 0x506680, opacity: 0.22),
        setupDetail: Color(hex: 0x5d6772),
        spinnerRing: Color(hex: 0x9aa6b2), spinnerArc: Color(hex: 0x1b1f24),
        toastBox: Color(hex: 0x1b1f24, opacity: 0.6),
        cardOn: Card(
            glass: Fade(Color(hex: 0xf4f8fb), Color(hex: 0xd6e2ec)), title: Color(hex: 0x000000), line: Color(hex: 0x1e1e1e),
            count: Color(hex: 0x292929), times: Color(hex: 0x000000), barFill: Color(hex: 0x6993c5),
            barTrack: Color(hex: 0x787880, opacity: 0.24)),
        cardOff: Card(
            glass: Fade(Color(hex: 0x494c4d), Color(hex: 0x3a4045)), title: Color(hex: 0x191919), line: Color(hex: 0x191919),
            count: Color(hex: 0x1a1a1a), times: Color(hex: 0x191919), barFill: Color(hex: 0x1c2232),
            barTrack: Color(hex: 0x34373a)))

    /// White: the Mac's values on white glass.
    static let white: PocketPalette = {
        var p = mac
        p.glass = Fade(Color(hex: 0xffffff), Color(hex: 0xf0f1f3))
        p.cardOn.glass = p.glass
        p.cardOff.glass = Fade(Color(hex: 0x505050), Color(hex: 0x474849))
        p.cardOff.barTrack = Color(hex: 0x3b3b3c)
        return p
    }()

    /// Dark's one grey for a box over the screen: the toast and the big letter.
    private static let darkBox = Color(hex: 0x545d68, opacity: 0.74)

    static let dark = PocketPalette(
        glass: Fade(Color(hex: 0x22262b), Color(hex: 0x121417)),
        ink: Color(hex: 0xf2f4f6),
        detail: Color(hex: 0x8b95a0),
        value: Color(hex: 0x6db1f5),
        swatchLine: Color(hex: 0xffffff, opacity: 0.35),
        titleBar: Fade(Color(hex: 0x454b53), Color(hex: 0x272b31)),
        titleBarLine: Color(hex: 0x3a4149),
        // The built light, 0.5 and 0.95, brought down so that it ends at 16 %.
        markLightMiddle: Color(hex: 0xffffff, opacity: 0.084), markLightEnd: Color(hex: 0xffffff, opacity: 0.16),
        holdShackle: Fade(hex: [(0, 0xf4f5f7), (1, 0xd9dce2)]),
        holdBody: Fade(hex: [(0, 0xe6e8ec), (1, 0xb4bac4)]),
        batteryLight: Color(hex: 0xffffff, opacity: 0.16),
        paneShadow: Color(hex: 0x000000, opacity: 0.7),
        rowLine: Color(hex: 0xffffff, opacity: 0.05),
        rowSpeaker: Color(hex: 0x7fb2ea),
        scrollBar: Color(hex: 0x8f99a3),
        letterBox: darkBox,
        nowTitle: Color(hex: 0xffffff),
        nowLine: Color(hex: 0xe4e7ea),
        nowCount: Color(hex: 0xc9ced4),
        quality: Color(hex: 0xc9ced4), dolby: Color(hex: 0xc9ced4),
        times: Color(hex: 0xf2f4f6),
        modeOff: Color(hex: 0x59626c), modeOn: Color(hex: 0xc5ccd4),
        modeDigit: Color(hex: 0x1b1f24),  // waits for Jason's OK
        barTrack: Fade(hex: [
            (0, 0x0b0c0e), (0.04, 0x0b0c0e), (0.09, 0x41464c), (0.28, 0x383c42), (0.5, 0x33373c), (0.54, 0x282b2f),
            (0.74, 0x2b2e33), (0.88, 0x303338), (0.94, 0x2c2f34), (0.97, 0x0e0f11), (1, 0x0e0f11),
        ]),
        barReflectionEmpty: Fade(Color(hex: 0xffffff, opacity: 0.08), Color(hex: 0xffffff, opacity: 0)),
        barReflectionFill: Fade(Color(hex: 0x5aaff0, opacity: 0.5), Color(hex: 0x5aaff0, opacity: 0.25)),
        coverEdge: Color(hex: 0xffffff, opacity: 0.1),
        sliderChosen: Color(hex: 0xffffff), sliderOther: Color(hex: 0x8b95a0), sliderName: Color(hex: 0xe4e7ea),
        sun: Color(hex: 0xf2f4f6),
        flowName: Color(hex: 0xffffff), flowArtist: Color(hex: 0xc3c9d0),
        flowEdge: Color(hex: 0xffffff, opacity: 0.1),
        panel: Color(hex: 0x1d2125),
        panelBar: Fade(hex: [(0, 0x66768d), (0.44, 0x4d5d75), (0.56, 0x435269), (1, 0x38475d)]),
        panelLine: Color(hex: 0xffffff, opacity: 0.07),
        panelEdge: Color(hex: 0xffffff, opacity: 0.14),
        panelShadow: Color(hex: 0x000000, opacity: 0.7), panelShadowRadius: 3.5,
        aboutName: steel([0xffffff, 0xdfe4e9, 0xa3acb6, 0xbcc4cc, 0xf1f4f6]),
        aboutLines: steel([0xc4cbd2, 0xa9b2bb, 0x7c8691, 0x8f99a3, 0xc9d0d6]),
        plateBelow: .clear, plateAbove: Color(hex: 0x000000, opacity: 0.8),
        textBelow: .clear, textAbove: Color(hex: 0x000000, opacity: 0.8),
        cappyShadow: Color(hex: 0x000000, opacity: 0.2), darkCappy: true,
        shapeFirst: Color(hex: 0x434b54), shapeSecond: Color(hex: 0x31373e),
        sweep: Color(hex: 0xffffff, opacity: 0.11),
        emptyCoverTop: 0x4b555f, emptyCoverBottom: 0x31383f, emptyCoverNote: 0x8f99a3,
        emptyCoverDimTop: 0x34393f, emptyCoverDimBottom: 0x272a2e, emptyCoverDimNote: 0x626a73,
        messageMark: Fade(Color(hex: 0x8391a0), Color(hex: 0x5a6672)),
        messageDetail: Color(hex: 0xb3bbc4),
        pill: Color(hex: 0xffffff, opacity: 0.13), pillEdge: Color(hex: 0xffffff, opacity: 0.16),
        setupDetail: Color(hex: 0xb3bbc4),
        spinnerRing: Color(hex: 0x8f99a3), spinnerArc: Color(hex: 0xf2f4f6),
        toastBox: darkBox,
        cardOn: Card(
            glass: Fade(Color(hex: 0x22262b), Color(hex: 0x121417)), title: Color(hex: 0xffffff), line: Color(hex: 0xe4e7ea),
            count: Color(hex: 0xc9ced4), times: Color(hex: 0xf2f4f6), barFill: Color(hex: 0x7fb2ea),
            barTrack: Color(hex: 0x969ca8, opacity: 0.32)),
        cardOff: Card(
            glass: Fade(Color(hex: 0x0a0b0c), Color(hex: 0x060606)), title: Color(hex: 0x8c8c8c), line: Color(hex: 0x787878),
            count: Color(hex: 0x707070), times: Color(hex: 0x8c8c8c), barFill: Color(hex: 0x4b6a8c),
            barTrack: Color(hex: 0x303236)))

    /// The steel's stops on About.
    private static func steel(_ colors: [UInt32]) -> Fade { Fade(hex: Array(zip([0, 0.3, 0.52, 0.7, 1], colors))) }
}

private struct PocketPaletteKey: EnvironmentKey {
    static let defaultValue = PocketPalette.mac
}

extension EnvironmentValues {
    /// The colors of the screen that is drawn: the Mac's by default.
    var pocketPalette: PocketPalette {
        get { self[PocketPaletteKey.self] }
        set { self[PocketPaletteKey.self] = newValue }
    }
}

/// The iPhone's colors: the look that Core gives for the setting and the iPhone's Light or Dark Mode.
/// The mode is read here, in the drawing pass, so a change shows on all parts in the same frame.
struct PhonePalette: ViewModifier {
    let state: AppState
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let look = state.screenLook(systemDark: colorScheme == .dark)
        content.environment(\.pocketPalette, .set(look))
            // The toast's blur is a system material, which takes the system's mode: Dark is the
            // same with the setting on On and the iPhone in Light Mode. White stays as built.
            .environment(\.colorScheme, look == .dark ? .dark : colorScheme)
    }
}

/// Tells the app the iPhone's Light or Dark Mode, for Core (`.systemLook`): the lock screen card and
/// the log need it. Three moments: when the view first shows (the launch), when the mode changes in
/// front, and when the app is in front again. Never while the app is not in front: iOS then draws
/// the app in both looks for the app switcher. A change of the setting reports again, for the log.
public struct LookReport: ViewModifier {
    private struct Look: Equatable { var dark: Bool, front: Bool, setting: DarkMode }

    let state: AppState
    let report: @MainActor (_ dark: Bool) -> Void
    @Environment(\.colorScheme) private var colorScheme

    public init(state: AppState, report: @escaping @MainActor (_ dark: Bool) -> Void) {
        self.state = state
        self.report = report
    }

    public func body(content: Content) -> some View {
        content.onChange(of: Look(dark: colorScheme == .dark, front: state.appFront, setting: state.darkMode), initial: true) { _, look in
            if look.front { report(look.dark) }
        }
    }
}
