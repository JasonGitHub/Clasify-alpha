import ClasifyCore
import Foundation
import SwiftUI

/// CLA-339 (Jason "ok build it" 19:08 JST 12-15): the lock card's Live Activity on the Apple
/// Watch's Smart Stack (`.small`). A small myPod screen: the tilted cover, title, artist, the
/// place in the list, the time bar, and the title bar's play / pause mark, which shows the
/// state and is the one button. Spec: design-review/iphone-cx/watch-card/watch-card-build-spec.md.
/// It draws the content's thumbnail only: the App Group's sharp cover file is not documented
/// as readable on the watch.
public struct LockWatchCard: View {
    let content: LockCardContent
    /// Nil on the watch: the bar runs on its own (the system's timer bar). A date draws it still,
    /// at that time, with the built bar: for the pictures.
    let still: Date?
    /// The mark's 44 point target, wrapped by the Live Activity in its play / pause intent.
    let mark: (AnyView) -> AnyView
    /// Wrist down (always-on): the lock card's Off look.
    @Environment(\.isLuminanceReduced) private var off

    public init(content: LockCardContent, still: Date? = nil, mark: @escaping (AnyView) -> AnyView = { $0 }) {
        self.content = content
        self.still = still
        self.mark = mark
    }

    /// The card's sizes for one watch's canvas. The spec is drawn for the Ultra's 191 x 81.5.
    /// The screen stretches with the width (the text gets the extra room). A canvas under 78
    /// high scales the cover, the text, the mark and their tops by height / 81.5. The body, the
    /// edge, the glass and the bar keep their points.
    public struct Metrics: Equatable, Sendable {
        public let canvas: CGSize
        public let scale: CGFloat

        public static let designHeight: CGFloat = 81.5
        static let scaleBelow: CGFloat = 78

        public init(canvas: CGSize) {
            self.canvas = canvas
            scale = canvas.height < Self.scaleBelow ? canvas.height / Self.designHeight : 1
        }

        /// The edge's inset from the card, and the glass's inset in the edge.
        static let edgeInset: CGFloat = 5, glassInset: CGFloat = 1.5
        static let edgeCorner: CGFloat = 13, glassCorner: CGFloat = 11.5
        /// The bar: from the glass's sides and bottom, its height.
        static let barSide: CGFloat = 8, barBottom: CGFloat = 6, barHeight: CGFloat = 4

        /// The glass, inside the edge.
        public var glass: CGSize {
            let inset = 2 * (Self.edgeInset + Self.glassInset)
            return CGSize(width: canvas.width - inset, height: canvas.height - inset)
        }
        public var cover: CGFloat { 42 * scale }
        public var coverOrigin: CGPoint { CGPoint(x: 8 * scale, y: 7 * scale) }
        public var textLeft: CGFloat { 66 * scale }
        public var titleTop: CGFloat { 8 * scale }
        public var artistTop: CGFloat { 26 * scale }
        public var placeTop: CGFloat { 41 * scale }
        public var titleSize: CGFloat { 15 * scale }
        public var artistSize: CGFloat { 12 * scale }
        public var placeSize: CGFloat { 11 * scale }
        /// The built `TitleMark` (10 x 11) drawn at 12 x 13.2, 9 from the glass's right, at the
        /// place line's top.
        public var markSize: CGSize { CGSize(width: 12 * scale, height: 13.2 * scale) }
        public var markRight: CGFloat { 9 * scale }
        public var markTop: CGFloat { 41 * scale }
        /// The mark's center in the glass.
        public var markCenter: CGPoint {
            CGPoint(x: glass.width - markRight - markSize.width / 2, y: markTop + markSize.height / 2)
        }
    }

    /// The mark's touch target, centred on the mark.
    public static let target: CGFloat = 44

    /// "2 of 13", or nil when the song is not in its list (`count` 0).
    static func place(_ content: LockCardContent) -> String? {
        content.count > 0 ? "\(content.position) of \(content.count)" : nil
    }

    /// The mark shows the state, as the iPhone's title bar: play while playing.
    static func markIcon(playing: Bool) -> Icon { playing ? .play : .pause }

    private var look: LockLook { LockLook(off: off, screen: content.screen ?? .white) }

    public var body: some View {
        GeometryReader { geo in
            card(Metrics(canvas: geo.size))
        }
    }

    private func card(_ m: Metrics) -> some View {
        ZStack(alignment: .topLeading) {
            look.glass
            art(m).offset(x: m.coverOrigin.x, y: m.coverOrigin.y)
            lines(m)
            bar
                .frame(height: Metrics.barHeight)
                .padding(.horizontal, Metrics.barSide)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, Metrics.barBottom)
            markButton(m)
        }
        .frame(width: m.glass.width, height: m.glass.height, alignment: .topLeading)
        .clipShape(RoundedRectangle(cornerRadius: Metrics.glassCorner))
        .padding(Metrics.glassInset)
        .background(RoundedRectangle(cornerRadius: Metrics.edgeCorner).fill(look.edge))
        .padding(Metrics.edgeInset)
        .frame(width: m.canvas.width, height: m.canvas.height)
        .background(look.body)
    }

    /// The built tilted cover and its reflection, as the lock card's (wrist down: through the formula).
    private func art(_ m: Metrics) -> some View {
        let image = content.coverImage
        let art = CoverArt(image: off ? image.flatMap(LockDim.image) : image, notesSize: m.cover * 80 / 150, dim: off)
        return VStack(spacing: 0) {
            art.frame(width: m.cover, height: m.cover).clipped()
            art.reflection(side: m.cover, height: m.cover * 0.17, strength: 0.4)
        }
        .modifier(Tilt(perspective: 0.001259 * 126.6 / m.cover))
        .accessibilityHidden(true)
    }

    private func lines(_ m: Metrics) -> some View {
        // The title and the artist run to the glass's right; the place line stops before the mark.
        let markLeft = m.glass.width - m.markRight - m.markSize.width
        return ZStack(alignment: .topLeading) {
            line(content.title, size: m.titleSize, color: look.title, top: m.titleTop, right: 8)
            line(content.artist, size: m.artistSize, color: look.artist, top: m.artistTop, right: 8)
            if let place = Self.place(content) {
                line(place, size: m.placeSize, color: look.position, top: m.placeTop,
                     right: m.glass.width - markLeft + 4)
            }
        }
        .padding(.leading, m.textLeft)
        .frame(width: m.glass.width, alignment: .topLeading)
    }

    private func line(_ text: String, size: CGFloat, color: Color, top: CGFloat, right: CGFloat) -> some View {
        FadeLine(Text(text).font(.helvetica(size, bold: true)).foregroundStyle(color))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.trailing, right)
            .offset(y: top)
    }

    /// Playing on the watch, the system moves its bar with no updates from the app.
    private var live: Bool { still == nil && content.playing && content.duration > 0 }

    @ViewBuilder private var bar: some View {
        if live {
            ProgressView(timerInterval: content.playRange, countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .progressViewStyle(.linear)
            .tint(look.barFill)
        } else {
            let at = content.elapsed(at: still ?? content.at)
            let fraction = content.duration > 0 ? min(max(at / content.duration, 0), 1) : 0
            GeometryReader { geo in
                Capsule().fill(look.barTrack)
                    .overlay(alignment: .leading) { Capsule().fill(look.barFill).frame(width: geo.size.width * fraction) }
            }
        }
    }

    /// The mark on its 44 point target, wrapped by `mark`. Wrist down it is a flat #1c2232 shape.
    private func markButton(_ m: Metrics) -> some View {
        let icon = Self.markIcon(playing: content.playing)
        let size = m.markSize
        let shape: AnyView = off
            ? AnyView(TitleMark.shape(icon)
                .fill(look.barFill)
                .frame(width: icon.viewBox.width, height: icon.viewBox.height, alignment: .topLeading)
                .scaleEffect(x: size.width / icon.viewBox.width, y: size.height / icon.viewBox.height, anchor: .topLeading)
                .frame(width: size.width, height: size.height, alignment: .topLeading))
            : AnyView(TitleMark(icon: icon, label: "")
                .scaleEffect(x: size.width / TitleMark.size.width, y: size.height / TitleMark.size.height, anchor: .topLeading)
                .frame(width: size.width, height: size.height, alignment: .topLeading))
        return mark(AnyView(shape.frame(width: Self.target, height: Self.target).contentShape(Rectangle())))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Play or pause")
            .accessibilityValue(content.playing ? "Playing" : "Paused")
            .position(m.markCenter)
    }

    /// The mark's press look: a black 12 % circle on its 44 point target while it is held.
    public static func markLook(_ label: some View, pressed: Bool) -> some View {
        label.background {
            Circle().fill(.black.opacity(0.12))
                .frame(width: target, height: target)
                .opacity(pressed ? 1 : 0)
                .allowsHitTesting(false)
        }
    }
}
