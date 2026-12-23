import ClasifyCore
import SwiftUI

/// Part 9 of the inner album screen (#1170, plan section 11; spec "Other states", Jason's build
/// OKs 01:18 and 02:32 JST 12-23): the screen's own looks before and without albums. Loading,
/// No Albums Yet, No Downloaded Albums, Can't Reach, and the airplane while offline. Same places
/// as the albums: the strip, the title lines and the bar. #1265: the welcome look before setup is
/// done and Access Is Off after it, on the same empty strip. Only `innerLook` decides; nothing here
/// changes the state. The button sends the action the reducer already takes (`.openMusicApp`,
/// or `.select` for Try Again, as the front's Can't Reach and the song page's).
enum InnerStates {
    /// What a state shows in place of the albums. Nil: the albums (or today's screen).
    static func message(_ look: InnerLook) -> InnerMessage? {
        switch look {
        case .noAlbums:
            InnerMessage(mark: .notes, title: "No Albums Yet", line: "Albums you add in Apple Music show up here.",
                         button: "Open Apple Music", action: .openMusicApp)
        case .noDownloads:
            InnerMessage(mark: .notes, title: "No Downloaded Albums", line: "Albums you download in Apple Music show up here.",
                         button: "Open Apple Music", action: .openMusicApp)
        case .cantReach:
            InnerMessage(mark: .cloud, title: "Can’t Reach Apple Music", line: "Check your connection.",
                         button: "Try Again", action: .select)
        case .welcome:  // #1265: no button, no touch does anything
            InnerMessage(mark: .notes, title: "Welcome to myPod", line: "Close your iPhone to set up.", button: nil, action: nil)
        case .accessOff:  // #1265: the button does what the outer screen's Open Settings row does
            InnerMessage(mark: .notes, title: "Access Is Off", line: "Turn it on in Settings.",
                         button: "Open Settings", action: .openSettings)
        case .today, .loading, .albums:
            nil
        }
    }

    /// The airplane shows on every look of the screen while the phone is offline (spec 02:32 JST).
    static func airplane(_ state: AppState) -> Bool { state.innerShows && state.isOffline }

    /// The neutral background and the empty strip: every look but the albums.
    static func neutral(_ look: InnerLook) -> Bool { look == .loading || message(look) != nil }

    /// The passing light on the empty cover `k` places right of the middle at time `t`: 0 (just
    /// left of the cover) to 1 (just past it), one pass every 1.5 s. Each cover starts 0.07 s after
    /// the one left of it (the mock's `--w`: (i - HOME) x 0.07 - 3 s), so the light runs on along
    /// the strip.
    static func light(at t: Double, cover k: Int) -> Double {
        let delay = Double(k) * 0.07 - 3
        let pass = (t - delay) / 1.5
        return pass - pass.rounded(.down)
    }

    /// The empty strip: covers from `seen` places left of the middle to `seen` right, as the strip
    /// at rest would draw them (the side ones the side fade leaves out are not drawn).
    static func strip(_ layout: InnerLayout) -> (middle: Int, covers: [InnerShownCover]) {
        let half = Int(layout.measures.seen)
        return (half, layout.covers(count: 2 * half + 1, place: Double(half)).map { InnerShownCover(index: $0.index, pose: $0.pose) })
    }
}

/// A state's words, mark and button (none on the welcome look, #1265).
struct InnerMessage: Equatable {
    enum Mark: Equatable { case notes, cloud }
    let mark: Mark
    let title: String
    let line: String
    let button: String?
    let action: Action?
}

/// The states' sizes that are not the albums' (the mocks' `#wait`, `.msg button`, `#air`). The
/// title lines use the albums' own (`InnerMeasures`): the words sit where the title and artist do.
struct InnerStateSizes: Equatable {
    /// Loading: the two shapes at the title's and the artist's places, and their gaps.
    var titleShape: CGSize, titleDown: CGFloat, lineShape: CGSize, lineDown: CGFloat
    /// The button: height, top, side padding (radius = half the height).
    var buttonHeight: CGFloat, buttonTop: CGFloat, buttonPad: CGFloat
    /// The airplane: its box, top and right margin.
    var airplane: CGSize, airplaneTop: CGFloat, airplaneRight: CGFloat
    /// The mark in the middle cover, as a share of its side.
    static let notes: CGFloat = 0.31, cloud: CGFloat = 0.35

    static let duo = InnerStateSizes(titleShape: CGSize(width: 162, height: 19), titleDown: 7,
                                     lineShape: CGSize(width: 98, height: 12), lineDown: 19,
                                     buttonHeight: 48, buttonTop: 580, buttonPad: 28,
                                     airplane: CGSize(width: 22, height: 20), airplaneTop: 29, airplaneRight: 38)
    static let side = InnerStateSizes(titleShape: CGSize(width: 138, height: 16), titleDown: 6,
                                      lineShape: CGSize(width: 84, height: 11), lineDown: 14,
                                      buttonHeight: 44, buttonTop: 360, buttonPad: 26,
                                      airplane: CGSize(width: 22, height: 20), airplaneTop: 26, airplaneRight: 40)

    static func of(_ m: InnerMeasures) -> InnerStateSizes { m == .duo ? duo : side }
}

/// The look of the screen when it shows no albums: the empty strip and its words, in design
/// points (the screen scales it). `time`: the passing light's time; nil runs the screen's clock.
struct InnerStateLayer: View {
    let state: AppState
    let layout: InnerLayout
    var time: Double?
    var input: @MainActor (Action) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let look = state.innerLook
        if look == .loading {
            if let time {
                InnerLoadingLook(layout: layout, light: reduceMotion ? nil : time)
            } else if reduceMotion {
                InnerLoadingLook(layout: layout, light: nil)
            } else {
                TimelineView(.animation) { t in
                    InnerLoadingLook(layout: layout, light: t.date.timeIntervalSinceReferenceDate)
                }
            }
        } else if let message = InnerStates.message(look) {
            InnerMessageLook(message: message, layout: layout, input: input)
        }
    }
}

/// Loading (spec): empty covers in all places with a light passing over them, and two shapes
/// at the title's and the artist's places. No swipe, no opening (the reducer takes none). No
/// "Loading..." text; VoiceOver reads "Loading albums".
struct InnerLoadingLook: View {
    let layout: InnerLayout
    /// The clock for the passing light; nil: none (Reduce Motion).
    let light: Double?

    var body: some View {
        let m = layout.measures, sizes = InnerStateSizes.of(m), strip = InnerStates.strip(layout)
        ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                ForEach(strip.covers) { c in
                    InnerCover(image: nil, pose: c.pose, side: CGFloat(m.side),
                               empty: InnerEmptyCover.Look(note: true, light: light.map { InnerStates.light(at: $0, cover: c.index - strip.middle) }))
                        .position(x: CGFloat(m.center + c.pose.x), y: CGFloat(m.top + m.side / 2))
                }
            }
            .frame(width: CGFloat(m.width), height: CGFloat(m.height), alignment: .topLeading)
            .innerFade(layout)
            VStack(spacing: 0) {
                RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(56.0 / 255))
                    .frame(width: sizes.titleShape.width, height: sizes.titleShape.height)
                    .padding(.top, sizes.titleDown)
                RoundedRectangle(cornerRadius: 3).fill(Color.white.opacity(36.0 / 255))
                    .frame(width: sizes.lineShape.width, height: sizes.lineShape.height)
                    .padding(.top, sizes.lineDown)
            }
            .frame(width: CGFloat(m.width))
            .offset(y: CGFloat(m.top + m.side + m.titleGap))
        }
        .frame(width: CGFloat(m.width), height: CGFloat(m.height), alignment: .topLeading)
        .accessibilityElement()
        .accessibilityLabel("Loading albums")
    }
}

/// No Albums Yet, No Downloaded Albums, Can't Reach (spec): one empty cover with a mark in the
/// middle, faint empty covers beside it that fade out to the edges, the words at the title's
/// place, and a glass button at the bar's place. No playing bar (`innerBar` is nil).
struct InnerMessageLook: View {
    let message: InnerMessage
    let layout: InnerLayout
    var input: @MainActor (Action) -> Void = { _ in }

    var body: some View {
        let m = layout.measures, sizes = InnerStateSizes.of(m), strip = InnerStates.strip(layout)
        let side = CGFloat(m.side), titleTop = CGFloat(m.top + m.side + m.titleGap)
        ZStack(alignment: .topLeading) {
            // The mock's `.none #flow`: the empty places at 85 %, faded out to both edges
            // (clear at 2 %, full from 34 %), in place of the side fade. The middle place too
            // (CLA-402): the mock draws it under the message cover, and its shadow joins the
            // cover's (left out, the shadow read 46 beside the cover and 31 under it; mock 38, 24).
            ZStack(alignment: .topLeading) {
                ForEach(strip.covers) { c in
                    InnerCover(image: nil, pose: c.pose, side: side, empty: InnerEmptyCover.Look(note: false, light: nil))
                        .position(x: CGFloat(m.center + c.pose.x), y: CGFloat(m.top + m.side / 2))
                }
            }
            .frame(width: CGFloat(m.width), height: CGFloat(m.height), alignment: .topLeading)
            .compositingGroup()
            .mask {
                LinearGradient(stops: [.init(color: .clear, location: 0.02), .init(color: .black, location: 0.34),
                                       .init(color: .black, location: 0.66), .init(color: .clear, location: 0.98)],
                               startPoint: .leading, endPoint: .trailing)
            }
            .opacity(0.85)
            InnerMessageCover(mark: message.mark, side: side)
                .position(x: CGFloat(m.center), y: CGFloat(m.top + m.side / 2))
            // No "…" (#1252): today's texts fit whole; a longer one would fade out at its end.
            VStack(spacing: 0) {
                FadeLine(Text(message.title).font(.system(size: CGFloat(m.titleSize), weight: .bold)).tracking(-0.3))
                    .foregroundStyle(Color.white)
                    .frame(height: CGFloat(m.titleLine))
                FadeLine(Text(message.line).font(.system(size: CGFloat(m.artistSize), weight: .medium)))
                    .foregroundStyle(Color.white.opacity(0.66))
                    .frame(height: CGFloat(m.artistLine))
                    .padding(.top, CGFloat(m.subtitleGap))
            }
            .frame(width: CGFloat(m.width))
            .offset(y: titleTop)
            .accessibilityElement(children: .combine)
            if let button = message.button, let action = message.action {
                InnerGlassButton(title: button, sizes: sizes, scale: CGFloat(layout.scale)) { input(action) }
                    .frame(width: CGFloat(m.width))
                    .offset(y: sizes.buttonTop)
            }
        }
        .frame(width: CGFloat(m.width), height: CGFloat(m.height), alignment: .topLeading)
    }
}

/// The mock's `.slv`: a flat empty cover with its mark (the note, or the cloud for Can't Reach),
/// a deep shadow, a faint edge and a light top line.
struct InnerMessageCover: View {
    let mark: InnerMessage.Mark
    let side: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: InnerCover.radius, style: .circular)
        ZStack {
            // `0 26px 60px rgba(0,0,0,.46)`, worked out as CSS does, under the cover in its own room
            // as the strip's covers draw theirs (CLA-402: as a `.background` it showed nothing
            // beside the cover: 46 over a 45 background, mock 38).
            if let shadow = InnerCoverShadow.css(width: side, height: side, down: 26, blur: 60, alpha: 0.46) {
                let room = side + 2 * InnerCoverShadow.pad
                Image(decorative: shadow, scale: 1).resizable().frame(width: room, height: room)
            }
            face(shape)
        }
        .frame(width: side, height: side)
    }

    private func face(_ shape: RoundedRectangle) -> some View {
        InnerEmptyCover(side: side, look: InnerEmptyCover.Look(note: false, light: nil))
            .overlay {
                Group {
                    switch mark {
                    case .notes:
                        IconView(.note, width: side * InnerStateSizes.notes, height: side * InnerStateSizes.notes)
                    case .cloud:
                        // The built Can't Reach cloud (CLA-372), the same SVG as the mock's.
                        MessageMarkShape(kind: .cloud).fill(Color.white)
                            .frame(width: side * InnerStateSizes.cloud, height: side * InnerStateSizes.cloud * 9 / 12)
                    }
                }
                .foregroundStyle(Color.white)
                .opacity(0.62)
                .shadow(color: .black.opacity(0.25), radius: 0.5, y: 1)
            }
            .overlay(alignment: .top) {
                // `inset 0 1px 0 rgba(255,255,255,.22)`: a light line along the top edge.
                shape.stroke(Color.white.opacity(0.22), lineWidth: 2).frame(width: side, height: side)
                    .mask(alignment: .top) { Rectangle().frame(height: 1) }
            }
            .overlay { shape.strokeBorder(Color.white.opacity(0.1), lineWidth: 0.75) }
            .frame(width: side, height: side)
            .clipShape(shape)
    }
}

/// The mock's glass button ("Open Apple Music", "Try Again"): white 13 %, a hairline edge,
/// 16 semibold. Its touch area is never under 44 window points (a phone on its side at .85).
struct InnerGlassButton: View {
    let title: String
    let sizes: InnerStateSizes
    let scale: CGFloat
    let action: @MainActor () -> Void

    var body: some View {
        let h = sizes.buttonHeight
        let extra = max(0, (44 / max(scale, 0.01) - h) / 2)
        Button(action: action) {
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .fixedSize()  // a button always shows whole, never cut (#1252)
                .padding(.horizontal, sizes.buttonPad)
                .frame(height: h)
                .background(Capsule().fill(Color.white.opacity(0.13)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5))
                .padding(.vertical, extra)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, -extra)
    }
}

/// The airplane while offline: our traced glyph (`OfflineMark.shape`), white at 80 %, fitted
/// into its box as the mock's SVG (`viewBox -.5 0 9.88 9`), top right.
struct InnerAirplane: View {
    let measures: InnerMeasures

    var body: some View {
        let sizes = InnerStateSizes.of(measures), box = sizes.airplane
        let k = min(box.width / OfflineMark.box.width, box.height / OfflineMark.box.height)
        OfflineMark.shape
            .applying(CGAffineTransform(translationX: -OfflineMark.box.minX, y: 0).concatenating(CGAffineTransform(scaleX: k, y: k)))
            .fill(Color.white.opacity(0.8))
            .frame(width: OfflineMark.box.width * k, height: OfflineMark.box.height * k)
            .frame(width: box.width, height: box.height)
            .offset(x: CGFloat(measures.width) - sizes.airplaneRight - box.width, y: sizes.airplaneTop)
            .accessibilityElement()
            .accessibilityLabel("Offline")
    }
}

/// The neutral background of every look but the albums (the mock's `#bg::before`), under the
/// background's grain.
struct InnerStateBackdrop: View {
    var body: some View {
        ZStack {
            EllipticalGradient(colors: [Color(hex: 0x36404a), Color(hex: 0x1b2026)], center: UnitPoint(x: 0.5, y: 0.2),
                               startRadiusFraction: 0, endRadiusFraction: 0.9)
            InnerGrain.image.resizable(resizingMode: .tile)
        }
    }
}

/// The loading light over one empty cover (the mock's `.ph::after`): a band of white at 20 %
/// (clear at 40 % and 60 % of a gradient three covers wide, tilted 100 degrees) that runs from
/// left of the cover to past its right edge as `light` goes from 0 to 1. Drawn on the cover
/// before it is turned, so it turns with it.
struct InnerPassingLight: View {
    let side: CGFloat
    let light: Double

    var body: some View {
        // CSS 100deg on a 3 x 1 box: the gradient line runs from (-0.0135, 0.228) to (1.0135, 0.772).
        LinearGradient(stops: [.init(color: .white.opacity(0), location: 0.4), .init(color: .white.opacity(0.2), location: 0.5),
                               .init(color: .white.opacity(0), location: 0.6)],
                       startPoint: UnitPoint(x: -0.0135, y: 0.228), endPoint: UnitPoint(x: 1.0135, y: 0.772))
            .frame(width: side * 3, height: side)
            .offset(x: -2 * side * (1 - CGFloat(light)))
            .frame(width: side, height: side, alignment: .topLeading)
            .clipped()
            .allowsHitTesting(false)
    }
}
