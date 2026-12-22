import ClasifyCore
import QuartzCore
import SwiftUI

/// Skins 1 (#1170, plan section 12, part 6): the album screen of the iPhone Duo's inner display
/// held wide, and of an iPhone on its side: the background, the album strip and the title under
/// the middle cover. Only what the state says is drawn (`innerPlace`, `InnerStripPose`,
/// `InnerLayout`); the finger, the open album and the bar come in later parts. Sizes come from
/// `InnerLayout` (#1185), in design points, scaled to the window. The app does not show it yet.
struct InnerAlbumScreen: View {
    let state: AppState
    /// Backgrounds already made, by album ID. Tests pass them in: `ImageRenderer` runs no task.
    var backdrops: [String: CGImage] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            // The strip moves on the screen's clock only while a finger drags it or it glides.
            let moving = state.inner.drag != nil || state.inner.glide != nil
            TimelineView(.animation(paused: !moving)) { time in
                // Reduce Motion: no glide, the strip stands on its album at once (spec 10).
                let place = reduceMotion && state.inner.drag == nil
                    ? Double(state.innerIndex) : state.innerPlace(at: time.date.timeIntervalSinceReferenceDate)
                InnerAlbumFrame(state: state, place: place, size: geo.size, given: backdrops)
            }
        }
        .ignoresSafeArea()
    }
}

/// The screen at one place of the strip.
struct InnerAlbumFrame: View {
    let state: AppState
    let place: Double
    let size: CGSize
    var given: [String: CGImage] = [:]
    @Environment(\.artwork) private var artwork
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let layout = InnerLayout(width: size.width, height: size.height)
        let m = layout.measures, k = CGFloat(layout.scale)
        let albums = state.coverFlowAlbums
        // The design is centered in the window (a phone on its side wider than 956 x 440 scaled).
        let left = (size.width - CGFloat(m.width) * k) / 2
        let covers = layout.covers(count: albums.count, place: place).map { InnerShownCover(index: $0.index, pose: $0.pose) }
        let pixels = CGFloat(m.side) * k * displayScale
        ZStack(alignment: .topLeading) {
            InnerBackground(state: state, place: place, pixels: pixels, given: given)
                .frame(width: size.width, height: size.height)
            ZStack(alignment: .topLeading) {
                ForEach(covers) { c in
                    let id = albums[c.index].id
                    let image = CoverSize.album(id, small: state.albumCovers, large: state.albumLargeCovers, pixels: pixels, in: artwork)
                        ?? CoverSize.soft(id, small: state.albumCovers, large: state.albumLargeCovers, pixels: pixels,
                                          drawn: nil, in: artwork)
                    InnerCover(image: image, pose: c.pose, side: CGFloat(m.side))
                        .position(x: CGFloat(m.center + c.pose.x), y: CGFloat(m.top + m.side / 2))
                }
                InnerTitle(albums: albums, place: place, measures: m)
            }
            .frame(width: CGFloat(m.width), height: CGFloat(m.height), alignment: .topLeading)
            .scaleEffect(k, anchor: .topLeading)
            .offset(x: left)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .background(Color(hex: 0x0b0c0e))
        .clipped()
    }
}

/// A cover the strip draws, with its place in the album list as its identity.
struct InnerShownCover: Identifiable {
    let index: Int
    let pose: InnerStripPose.Cover
    var id: Int { index }
}

/// One cover of the strip, as the mock's `.cv`: radius 12, a shadow, black over it (`dark`),
/// the shade where the cover in front lies over it, a faint light edge, turned in 3D.
struct InnerCover: View {
    let image: CGImage?
    let pose: InnerStripPose.Cover
    let side: CGFloat
    static let radius: CGFloat = 12

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.radius, style: .circular)
        ZStack {
            if let image {
                Image(decorative: image, scale: 1).resizable().interpolation(.high).scaledToFill()
            } else {
                InnerEmptyCover(side: side)
            }
            Color.black.opacity(pose.dark)
            // The mock's gradient runs from the edge away from the cover in front; `shadeSide` -1 mirrors it.
            LinearGradient(stops: [.init(color: .clear, location: 0.04), .init(color: .black.opacity(0.16), location: 0.20),
                                   .init(color: .black.opacity(0.62), location: 0.42)],
                           startPoint: .trailing, endPoint: .leading)
                .scaleEffect(x: pose.shadeSide, y: 1)
                .opacity(pose.shade)
            shape.strokeBorder(Color.white.opacity(0.13), lineWidth: 0.75).opacity(pose.edge)
        }
        .frame(width: side, height: side)
        .clipShape(shape)
        .shadow(color: .black.opacity(0.42), radius: 25, y: 22)
        .projectionEffect(ProjectionTransform(Self.matrix(pose, side: side)))
        .opacity(pose.opacity)
    }

    /// The mock's `perspective(1400px) translate3d(0, 0, -back) rotateY(angle)` about the cover's center.
    static func matrix(_ pose: InnerStripPose.Cover, side: CGFloat) -> CATransform3D {
        let c = side / 2
        var eye = CATransform3DIdentity
        eye.m34 = -1 / CGFloat(InnerStripPose.perspective)
        var t = CATransform3DMakeTranslation(-c, -c, 0)
        t = CATransform3DConcat(t, CATransform3DMakeRotation(CGFloat(pose.angle * .pi / 180), 0, 1, 0))
        t = CATransform3DConcat(t, CATransform3DMakeTranslation(0, 0, -CGFloat(pose.back)))
        t = CATransform3DConcat(t, eye)
        return CATransform3DConcat(t, CATransform3DMakeTranslation(c, c, 0))
    }
}

/// The spec's empty cover: light from the top center (#5d6976, #434d58 at 48 %, #323a43) and a
/// white note, 31 % of the side, at 62 %.
struct InnerEmptyCover: View {
    let side: CGFloat

    var body: some View {
        RadialGradient(stops: [.init(color: Color(hex: 0x5d6976), location: 0), .init(color: Color(hex: 0x434d58), location: 0.48),
                               .init(color: Color(hex: 0x323a43), location: 1)],
                       center: .top, startRadius: 0, endRadius: side * 1.1)
            .overlay {
                IconView(.notes, width: side * 0.31, height: side * 0.31).foregroundStyle(Color.white.opacity(0.62))
            }
    }
}

/// The title and artist under the middle cover. They fade out half way to the next cover and
/// slide with the strip (`InnerStripPose.title`). A playlist's second line is "Playlist" (Jason's
/// card answer, 02:31 JST 12-23).
struct InnerTitle: View {
    let albums: [Album]
    let place: Double
    let measures: InnerMeasures
    /// The text's left and right margins in design points: 120 in both mocks (Duo and sideways).
    static let inset: CGFloat = 120

    var body: some View {
        if let t = InnerStripPose.title(place: place, count: albums.count) {
            let album = albums[t.album], m = measures
            VStack(spacing: 0) {
                Text(album.name)
                    .font(.system(size: CGFloat(m.titleSize), weight: .bold))
                    .tracking(-0.3)
                    .foregroundStyle(Color.white)
                    .frame(height: CGFloat(m.titleLine))
                Text(Labels.coverFlowLine(album))
                    .font(.system(size: CGFloat(m.artistSize), weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.66))
                    .frame(height: CGFloat(m.artistLine))
                    .padding(.top, CGFloat(m.subtitleGap))
            }
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(width: CGFloat(m.width) - 2 * Self.inset)
            .offset(x: Self.inset + CGFloat(t.x), y: CGFloat(m.top + m.side + m.titleGap))
            .opacity(t.opacity)
            .accessibilityElement(children: .combine)
        }
    }
}
