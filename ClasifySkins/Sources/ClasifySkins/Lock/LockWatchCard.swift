import ClasifyCore
import CoreText
import Foundation
import SwiftUI

/// CLA-351 (Jason "Okay, do it. Implement this version." 01:59 JST 12-16): the lock card's Live
/// Activity on the Apple Watch's Smart Stack (`.small`), a plain dark card: the tilted cover with
/// its reflection, and the title, artist and album. The watch gets the card through a rationed
/// sync, so it shows only what stays true: no time bar, no place in the list, no play / pause
/// mark, and no Screen glass (CLA-339's look is gone). A tap does what the system does for any
/// Live Activity. Spec: design-review/iphone-cx/watch-card/watch-card-dark-build-spec.md.
/// It draws the content's thumbnail only: the App Group's sharp cover file is not documented
/// as readable on the watch.
public struct LockWatchCard: View {
    let content: LockCardContent
    /// Wrist down (always-on): darker background, the cover at 42 %, dimmer text.
    @Environment(\.isLuminanceReduced) private var off

    public init(content: LockCardContent) {
        self.content = content
    }

    /// The card's sizes for one watch's canvas. The spec is drawn for the Ultra's 191 x 81.5.
    /// The text gets the extra width. A canvas under 78 high scales everything by height / 81.5.
    public struct Metrics: Equatable, Sendable {
        public let canvas: CGSize
        public let scale: CGFloat

        public static let designHeight: CGFloat = 81.5
        static let scaleBelow: CGFloat = 78

        public init(canvas: CGSize) {
            self.canvas = canvas
            scale = canvas.height < Self.scaleBelow ? canvas.height / Self.designHeight : 1
        }

        public var cover: CGFloat { 50 * scale }
        public var coverOrigin: CGPoint { CGPoint(x: 9 * scale, y: 9 * scale) }
        public var reflection: CGFloat { 18 * scale }
        public static let reflectionStrength = 0.35
        public var textLeft: CGFloat { 77 * scale }
        public var textRight: CGFloat { 7 * scale }
        public var titleSize: CGFloat { 16 * scale }
        public var artistSize: CGFloat { 13 * scale }
        public var albumSize: CGFloat { 13 * scale }

        /// The sizes of the lines drawn: title, artist and, when there is one, album.
        public func sizes(album: Bool) -> [CGFloat] {
            album ? [titleSize, artistSize, albumSize] : [titleSize, artistSize]
        }

        /// Each line's top. The lines stack in their real font boxes (`lineHeight`), and the
        /// block is centered on the cover (spec rule: it wins over the mock's tops).
        public func tops(album: Bool) -> [CGFloat] {
            let heights = sizes(album: album).map(Self.lineHeight)
            var top = coverOrigin.y + cover / 2 - heights.reduce(0, +) / 2
            return heights.map { height in
                defer { top += height }
                return top
            }
        }

        /// One line's box height in bold Helvetica Neue (the skins' `.helvetica(_, bold: true)`):
        /// ascent + descent + leading from Core Text.
        public static func lineHeight(_ size: CGFloat) -> CGFloat {
            let font = CTFontCreateWithName("HelveticaNeue-Bold" as CFString, size, nil)
            return CTFontGetAscent(font) + CTFontGetDescent(font) + CTFontGetLeading(font)
        }
    }

    /// The spec's colors, awake and wrist down.
    struct Look {
        let top: Color, bottom: Color
        let title: Color, artist: Color, album: Color
        /// The cover and its reflection, multiplied (1 = as is).
        let coverLight: Double

        static let awake = Look(top: Color(hex: 0x222224), bottom: Color(hex: 0x121213),
                                title: Color(hex: 0xffffff), artist: Color(hex: 0xc3c7cd), album: Color(hex: 0x868b93),
                                coverLight: 1)
        static let wristDown = Look(top: Color(hex: 0x0d0d0e), bottom: Color(hex: 0x070708),
                                    title: Color(hex: 0x8e8e93), artist: Color(hex: 0x6a6a6f), album: Color(hex: 0x4c4c50),
                                    coverLight: 0.42)
    }

    /// The color the Live Activity's background tint takes: the gradient's bottom, so a system
    /// platter behind the card (not confirmed on the watch) meets it.
    public static func tint(off: Bool) -> Color { off ? Look.wristDown.bottom : Look.awake.bottom }

    private var look: Look { off ? .wristDown : .awake }

    public var body: some View {
        GeometryReader { geo in
            card(Metrics(canvas: geo.size))
        }
    }

    private func card(_ m: Metrics) -> some View {
        ZStack(alignment: .topLeading) {
            LinearGradient.vertical(look.top, look.bottom)
            art(m).offset(x: m.coverOrigin.x, y: m.coverOrigin.y)
            lines(m)
        }
        .frame(width: m.canvas.width, height: m.canvas.height, alignment: .topLeading)
    }

    /// The built tilted cover and its reflection; wrist down, a plain multiply to 42 %.
    private func art(_ m: Metrics) -> some View {
        let art = CoverArt(image: content.watchCoverImage, notesSize: m.cover * 80 / 150)  // CLA-359 way B: HEIC redrawn
        return VStack(spacing: 0) {
            art.frame(width: m.cover, height: m.cover).clipped()
            art.reflection(side: m.cover, height: m.reflection, strength: Metrics.reflectionStrength)
        }
        .colorMultiply(Color(white: look.coverLight))
        .modifier(Tilt(perspective: 0.001259 * 126.6 / m.cover))
        .accessibilityHidden(true)
    }

    private func lines(_ m: Metrics) -> some View {
        let album = !content.album.isEmpty
        let tops = m.tops(album: album)
        let texts = album ? [content.title, content.artist, content.album] : [content.title, content.artist]
        let colors = [look.title, look.artist, look.album]
        let sizes = m.sizes(album: album)
        return ZStack(alignment: .topLeading) {
            ForEach(texts.indices, id: \.self) { i in
                FadeLine(Text(texts[i]).font(.helvetica(sizes[i], bold: true)).foregroundStyle(colors[i]))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: Metrics.lineHeight(sizes[i]))
                    .offset(y: tops[i])
            }
        }
        .padding(.leading, m.textLeft)
        .padding(.trailing, m.textRight)
        .frame(width: m.canvas.width, alignment: .topLeading)
    }
}
