import CoreText
import SwiftUI

/// CLA-372 (Jason "ok, build this" 01:49 JST 12-18; Designer 2's spec message-screens-build-spec.md,
/// mock https://claude.ai/artifact/HqQZfEmmfUgfgJDSPHdcm8): on the iPhone, a screen with no list
/// shows a grey mark with its reflection and one bold line, centered in the content. A full screen
/// draws the mark 66 points (the cloud 84 x 63) with the line 24 points under it; a half screen's
/// 150 point pane draws it 48 points wide with the line 18 points under it. The reflection does not
/// take room: the column is the mark, the gap and the line, as the mock's CSS. CLA-407: "Apple
/// Music access is off" has a button 22 points under the line, in the same centered column.
struct MessageMarkView: View {
    let mark: Labels.Mark
    /// The 150 point pane of a half screen (Artists, Albums, Playlists, the main menu).
    let half: Bool
    /// The old title and help line, read by VoiceOver (the spec's suggestion).
    let label: String

    @Environment(\.pocketPalette) private var palette
    /// The mock's line: 13 bold, CSS line-height 16.
    static let fontSize: CGFloat = 13, lineBox: CGFloat = 16

    /// The box the mark is drawn in: the mock's SVG width and height.
    var box: CGSize {
        switch (mark.kind, half) {
        case (.note, false): CGSize(width: 66, height: 66)
        case (.note, true): CGSize(width: 48, height: 48)  // the mock: an SVG of 66 x 66 drawn 48 wide
        case (.cloud, false): CGSize(width: 84, height: 63)
        case (.cloud, true): CGSize(width: 48, height: 36)
        }
    }

    var gap: CGFloat { half ? 18 : 24 }

    var body: some View {
        VStack(spacing: 0) {
            markAndLine
            if let button = mark.button { MessagePill(title: button).padding(.top, 22) }
        }
    }

    @ViewBuilder private var markAndLine: some View {
        let line = half ? (mark.halfLine ?? mark.line) : mark.line
        // CSS line-height 16: the half of the extra room above and below each line.
        let extra = max(0, Self.lineBox - Self.naturalLineHeight)
        VStack(spacing: 0) {
            glyph
                .overlay(alignment: .top) {
                    glyph
                        .scaleEffect(x: 1, y: -1)
                        .mask {
                            LinearGradient(stops: [.init(color: .black.opacity(0.45), location: 0),
                                                   .init(color: .clear, location: 0.42)],
                                           startPoint: .top, endPoint: .bottom)
                        }
                        .offset(y: box.height)
                }
            SharpText { b in Text(line).font(.helvetica(Self.fontSize * b, bold: true)).lineSpacing(extra * b) }
                .foregroundStyle(palette.ink)
                .padding(.vertical, extra / 2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, gap)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, half ? 8 : 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    /// The mark in its box, filled with the gradient in the glyph's own units (the mock's
    /// `gradientUnits="userSpaceOnUse"`).
    private var glyph: some View {
        let shape = MessageMarkShape(kind: mark.kind)
        let fit = shape.fit(in: box)
        let (y1, y2) = MessageMarkShape.gradientY(mark.kind)
        return shape
            .fill(LinearGradient(colors: [palette.messageMark.top, palette.messageMark.bottom],
                                 startPoint: UnitPoint(x: 0.5, y: (fit.ty + y1 * fit.scale) / box.height),
                                 endPoint: UnitPoint(x: 0.5, y: (fit.ty + y2 * fit.scale) / box.height)))
            .frame(width: box.width, height: box.height)
            .accessibilityHidden(true)
    }

    /// One line's height in bold Helvetica Neue 13: ascent + descent + leading from Core Text.
    static let naturalLineHeight: CGFloat = {
        let font = CTFontCreateWithName("HelveticaNeue-Bold" as CFString, fontSize, nil)
        return CTFontGetAscent(font) + CTFontGetDescent(font) + CTFontGetLeading(font)
    }()
}

/// A message's button (CLA-407), copied from the iPhone Duo's `InnerGlassButton`: glass with a
/// hairline edge inside, here 30 points high with bold 12 words. The front screen takes no touch,
/// so it shows what the center button does.
struct MessagePill: View {
    let title: String
    @Environment(\.pocketPalette) private var palette

    var body: some View {
        SharpText { b in Text(title).font(.helvetica(12 * b, bold: true)) }
            .foregroundStyle(palette.ink)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 18)
            .frame(height: 30)
            .background(Capsule().fill(palette.pill))
            .overlay(Capsule().strokeBorder(palette.pillEdge, lineWidth: 0.5))
    }
}

/// The mark's outline in the mock's SVG units, fitted into its box as SVG's `xMidYMid meet` does.
struct MessageMarkShape: Shape {
    let kind: Labels.Mark.Kind

    /// The mock's SVG view box.
    static func viewBox(_ kind: Labels.Mark.Kind) -> CGRect {
        switch kind {
        case .note: CGRect(x: 1.5, y: 0.5, width: 21, height: 21.5)
        case .cloud: CGRect(x: 0, y: 0, width: 12, height: 9)
        }
    }

    /// The gradient's top and bottom, in the SVG's units.
    static func gradientY(_ kind: Labels.Mark.Kind) -> (CGFloat, CGFloat) {
        switch kind {
        case .note: (1.9, 21.2)
        case .cloud: (0.8, 8.5)
        }
    }

    /// The scale and the offset that put the view box in the middle of `size`.
    func fit(in size: CGSize) -> (scale: CGFloat, tx: CGFloat, ty: CGFloat) {
        let v = Self.viewBox(kind)
        let scale = min(size.width / v.width, size.height / v.height)
        return (scale, (size.width - v.width * scale) / 2 - v.minX * scale, (size.height - v.height * scale) / 2 - v.minY * scale)
    }

    func path(in rect: CGRect) -> Path {
        let f = fit(in: rect.size)
        let t = CGAffineTransform(translationX: rect.minX + f.tx, y: rect.minY + f.ty).scaledBy(x: f.scale, y: f.scale)
        return Self.units(kind).applying(t)
    }

    /// The outline in the SVG's units.
    static func units(_ kind: Labels.Mark.Kind) -> Path {
        switch kind {
        case .note:
            return Icon.note.fill  // the same glyph as the cover placeholder's note (#1244: one outline)
        case .cloud:
            // "M3.2 8.5H9.2A2.35 2.35 0 0 0 9.55 3.85 3.3 3.3 0 0 0 3.35 3.05 2.75 2.75 0 0 0 3.2 8.5Z":
            // each arc's center from SVG's endpoint form; sweep 0 = decreasing angles (`clockwise`).
            var cloud = Path()
            cloud.move(to: CGPoint(x: 3.2, y: 8.5))
            cloud.addLine(to: CGPoint(x: 9.2, y: 8.5))
            cloud.addArc(center: CGPoint(x: 9.0821, y: 6.153), radius: 2.35,
                         startAngle: .degrees(87.125), endAngle: .degrees(-78.516), clockwise: true)
            cloud.addArc(center: CGPoint(x: 6.3146, y: 4.4996), radius: 3.3,
                         startAngle: .degrees(-11.353), endAngle: .degrees(-153.943), clockwise: true)
            cloud.addArc(center: CGPoint(x: 3.6371, y: 5.785), radius: 2.75,
                         startAngle: .degrees(-95.994), endAngle: .degrees(99.147), clockwise: true)
            cloud.closeSubpath()
            // Cut by a round-capped line 1.7 wide, then that line drawn 0.7 wide.
            var slash = Path()
            slash.move(to: CGPoint(x: 2.5, y: 8.15))
            slash.addLine(to: CGPoint(x: 9.9, y: 0.85))
            let cut = slash.strokedPath(StrokeStyle(lineWidth: 1.7, lineCap: .round))
            let drawn = slash.strokedPath(StrokeStyle(lineWidth: 0.7, lineCap: .round))
            return cloud.subtracting(cut).union(drawn)
        }
    }
}
