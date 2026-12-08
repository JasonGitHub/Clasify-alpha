import ClasifyCore
import SwiftUI

/// Paid flow: the pay screen in a launch build. Pay screen 2b, "Your song, waiting" (Jason
/// 02:06 JST 12-08, spec design-review/paid-flow/pay-screen-2b-spec.md): every step on a dark
/// stage. The song that waits (its cover, title, artist and album; "UP NEXT", or the bar at the
/// 10-minute lock), or the box; one line, and the "Join myPod" pill. In place: the wait for the
/// browser and "It's yours.". Points are the spec's, in this view's frame under the title bar.
/// Center or a click on the pill or the foot sends `.select`; the reducer decides.
struct PocketPay: View {
    let state: AppState
    let input: (Action) -> Void

    @Environment(\.animationTime) private var fixedTime
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.artwork) private var artwork
    @Environment(\.pocketScreenHeight) private var screenHeight

    /// The title bar with its line.
    static let top: CGFloat = 19
    /// The refund line's hint "Press center button to join" fades in over 0.4 s, 1.9 s after the
    /// screen opens, as Hello's text after its glow (spec D). The 2b hint shows at once.
    static let hintAt = 1.9, hintFade = 0.4
    /// Spec D: the steps change by fading through empty: 0.13 s out, 0.12 s empty, 0.13 s in.
    static let fadeOut = 0.13, fadeGap = 0.12

    /// 2b: the lines, and the gray of the spinner, its word, the foot and the hint.
    static let line = Color(hex: 0xf2f5f8), gray = Color(hex: 0x9aa6b2)

    private var height: CGFloat { screenHeight - Self.top }

    var body: some View {
        ZStack(alignment: .top) {
            stage
            step
                .id(state.payStep)
                .transition(stepFade)
        }
        .frame(width: Pocket.screenWidth, height: height, alignment: .top)
        .clipped()
        .animation(reduceMotion ? nil : .default, value: state.payStep)
    }

    /// The stage: an ellipse 160 x 100 at (50%, 34%): #435468, #1c242e at 60%, then #0b0e12.
    private var stage: some View {
        ZStack(alignment: .topLeading) {
            Color(hex: 0x0b0e12)
            EllipticalGradient(stops: [
                .init(color: Color(hex: 0x435468), location: 0), .init(color: Color(hex: 0x1c242e), location: 0.6),
                .init(color: Color(hex: 0x0b0e12), location: 1),
            ])
            .frame(width: 320, height: 200)
            .offset(x: Pocket.screenWidth / 2 - 160, y: height * 0.34 - 100)
        }
        .frame(width: Pocket.screenWidth, height: height)
        .accessibilityHidden(true)
    }

    /// The fade through empty; none with Reduce Motion, as the other screen changes.
    private var stepFade: AnyTransition {
        if reduceMotion { return .identity }
        return .asymmetric(
            insertion: .opacity.animation(.easeIn(duration: Self.fadeOut).delay(Self.fadeOut + Self.fadeGap)),
            removal: .opacity.animation(.easeOut(duration: Self.fadeOut)))
    }

    @ViewBuilder private var step: some View {
        switch state.payStep {
        case .joined: joined
        case .join, .failed, .waiting: hero
        }
    }

    /// The song or the box, the line, and under it the pill or the wait.
    private var hero: some View {
        let words = Labels.payWords(state)
        return ZStack(alignment: .top) {
            if let track = state.payTrack { song(track) } else { box }
            Text(words.line)
                .font(.helvetica(13, bold: true))
                .kerning(-0.1)
                .foregroundStyle(state.payStep == .join ? .white : Self.line)
                .frame(width: Pocket.screenWidth)
                .offset(y: 128)
            switch state.payStep {
            case .join, .failed: pill(words.pill).offset(y: 152)
            case .waiting: wait(words.under).offset(y: 152)
            case .joined: EmptyView()  // "It's yours." has its own view
            }
            if state.payStep == .join { hint(words.hint) }
            if !words.foot.isEmpty { foot(words.foot, tappable: state.payStep != .failed) }
        }
        .frame(width: Pocket.screenWidth, height: height, alignment: .top)
    }

    /// The song: the 100 point cover at (26, 9) in its blue glow, and the text column at x 140.
    private func song(_ track: Track) -> some View {
        let image = artwork.image(for: track.coverID)
        return ZStack(alignment: .topLeading) {
            EllipticalGradient(colors: [Color(hex: 0x9fd0ff, opacity: 0.45), Color(hex: 0x9fd0ff, opacity: 0)])
                .frame(width: 148, height: 144)
                .offset(x: 76 - 74, y: 59 - 72)
            CoverArt(image: image, notesSize: 44)
                .frame(width: 100, height: 100)
                .clipped()
                .overlay { Rectangle().strokeBorder(.white.opacity(0.38), lineWidth: 1) }
                .shadow(color: Color(hex: 0x9fd0ff, opacity: 0.4), radius: 6)
                .shadow(color: .black.opacity(0.6), radius: 8, y: 8)
                .offset(x: 26, y: 9)
            songText(track).offset(x: 140, y: state.payAt == nil ? 36 : 24)
        }
        .frame(width: Pocket.screenWidth, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }

    /// "UP NEXT" (or the bar at the 10-minute lock), the title, the artist and the album.
    private func songText(_ track: Track) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if state.payAt == nil {
                Text("UP NEXT").font(.helvetica(9, bold: true)).kerning(0.72).foregroundStyle(Color(hex: 0x7fb6ee))
                    .padding(.bottom, 4)
            }
            oneLine(track.title, .helvetica(12.5, bold: true), .white)
            oneLine(track.artist, .helvetica(10.5), Color(hex: 0xb5c1cc)).padding(.top, 2)
            if let album = track.album?.name, !album.isEmpty {
                oneLine(album, .helvetica(10.5), Color(hex: 0x8b98a5)).padding(.top, 1)
            }
            if let at = state.payAt { bar(at: at, duration: track.duration).padding(.top, 12) }
        }
        .frame(width: 140, alignment: .leading)
    }

    private func oneLine(_ text: String, _ font: Font, _ color: Color) -> some View {
        Text(text).font(font).foregroundStyle(color).lineLimit(1).truncationMode(.tail)
            .frame(width: 140, alignment: .leading)
    }

    /// The bar: 5 points, radius 3, white 18% with a blue fill; 3 under it the times and the pause sign.
    private func bar(at: Double, duration: Double) -> some View {
        let fraction = duration > 0 ? min(max(at / duration, 0), 1) : 0
        return VStack(spacing: 3) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3).fill(.white.opacity(0.18))
                RoundedRectangle(cornerRadius: 3)
                    .fill(LinearGradient(colors: [Color(hex: 0x9fd0ff), Color(hex: 0x5aa3f0)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 140 * fraction)
            }
            .frame(width: 140, height: 5)
            ZStack {
                // The pause sign as two bars: Helvetica has no "❚", and its fallback draws one block.
                HStack(spacing: 2) {
                    Rectangle().frame(width: 2.5, height: 7)
                    Rectangle().frame(width: 2.5, height: 7)
                }
                .foregroundStyle(Color(hex: 0xcfd8e0))
                .accessibilityLabel("Paused")
                HStack {
                    Text(Labels.time(at))
                    Spacer()
                    Text("-" + Labels.time(max(duration - at, 0)))
                }
                .foregroundStyle(Color(hex: 0x8b98a5))
            }
            .font(.helvetica(9))
            .frame(width: 140)
        }
    }

    /// The box picture, 90 points tall from 14 (Designer 2, 12-08), centered, with its mirror under it at 28%
    /// that fades out within 20% of its height (18 points), so it ends 6 points above the line at 128.
    private var box: some View {
        VStack(spacing: 0) {
            if let image = Self.art {
                let art = Image(platformImage: image).resizable().interpolation(.high).scaledToFit().frame(height: 90)
                art.accessibilityLabel("myPod in its box")
                art.scaleEffect(x: 1, y: -1)
                    .frame(height: 90 * 0.2, alignment: .top)
                    .clipped()
                    .mask(LinearGradient.vertical(.black, .clear))
                    .opacity(0.28)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: Pocket.screenWidth)
        .offset(y: 14)
    }

    @MainActor static let art = PocketAbout.art("pay-box")

    /// The pill: 127 x 25, radius 13, blue gloss with its top light and a soft blue shadow.
    private func pill(_ word: String) -> some View {
        Text(word)
            .font(.helvetica(12, bold: true))
            .foregroundStyle(.white)
            .frame(width: 127, height: 25)
            .background {
                RoundedRectangle(cornerRadius: 13)
                    .fill(LinearGradient(stops: [
                        .init(color: Color(hex: 0x6cb0f5), location: 0), .init(color: Color(hex: 0x3a85e0), location: 0.5),
                        .init(color: Color(hex: 0x1f6fd1), location: 1),
                    ], startPoint: .top, endPoint: .bottom))
                    .overlay(alignment: .top) {
                        Color.white.opacity(0.55).frame(height: 1).padding(.horizontal, 6)  // the inset top light
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 13))
                    .shadow(color: Color(hex: 0x1f6fd1, opacity: 0.35), radius: 1.5, y: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 13))
            .onTapGesture { input(.select) }
            .accessibilityAddTraits(.isButton)
    }

    /// The wait at the pill's place: the 8-bar spinner and its word, 7 points apart.
    private func wait(_ word: String) -> some View {
        HStack(spacing: 7) {
            BarSpinner()
            Text(word).font(.helvetica(12, weight: .semibold)).foregroundStyle(Self.gray)
        }
        .frame(width: Pocket.screenWidth, height: 25)
    }

    /// The foot: "Cancel" (a click cancels) or the error line, 10.5 points. Its line box ends
    /// 9 from the bottom: the mock's container at 6 plus its 3 padding (Designer 2's check).
    private func foot(_ text: String, tappable: Bool) -> some View {
        Text(text)
            .font(.helvetica(10.5))
            .foregroundStyle(Self.gray)
            .padding(.horizontal, 10).padding(.vertical, 3)
            .contentShape(Rectangle())
            .onTapGesture { if tappable { input(.select) } }
            .frame(maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, 6)
    }

    /// The hint, 11 points, 8 from the bottom: "Pay once. Keep it for good." at once; the
    /// refund line's "Press center button to join" fades in once, as built.
    private func hint(_ text: String) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: fixedTime != nil || !state.payRejoin)) { context in
            let t = (fixedTime ?? context.date.timeIntervalSinceReferenceDate) - state.payOpenedAt
            Text(text)
                .font(.helvetica(11))
                .foregroundStyle(Self.gray)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 8)
                .opacity(state.payRejoin ? min(max((t - Self.hintAt) / Self.hintFade, 0), 1) : 1)
        }
    }

    /// "It's yours.": a green 44 point circle with a white tick, the line 10 under it and the
    /// thanks 4 under that, centered between the title bar and 11 from the bottom.
    private var joined: some View {
        let words = Labels.payWords(state)
        return VStack(spacing: 0) {
            ZStack {
                Circle().fill(Color(hex: 0x2fa24c))
                Path { p in
                    p.move(to: CGPoint(x: 27, y: 48)); p.addLine(to: CGPoint(x: 41, y: 62)); p.addLine(to: CGPoint(x: 68, y: 33))
                }
                .applying(CGAffineTransform(scaleX: 44 / 94, y: 44 / 94))
                .stroke(.white, style: StrokeStyle(lineWidth: 9.5 * 44 / 94, lineCap: .round, lineJoin: .round))
            }
            .frame(width: 44, height: 44)
            Text(words.line).font(.helvetica(17, bold: true)).kerning(-0.2).foregroundStyle(Self.line).padding(.top, 10)
            Text(words.under).font(.helvetica(11)).foregroundStyle(Self.gray).padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 11)
    }
}

/// Spec D's spinner: 8 rounded bars (#9aa6b2 on the 2b stage), from 0.25 to full, turning in 8 steps every 0.8 s.
struct BarSpinner: View {
    @Environment(\.animationTime) private var fixedTime

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.1, paused: fixedTime != nil)) { context in
            let t = fixedTime ?? context.date.timeIntervalSinceReferenceDate
            let step = Int((t / 0.1).rounded(.down)) % 8
            ZStack {
                ForEach(0..<8, id: \.self) { i in
                    // The SVG's bar: x 11, y 2, 2.6 x 7, radius 1.3, in a 24.6 x 24 box.
                    RoundedRectangle(cornerRadius: 1.3 * 15 / 24.6)
                        .fill(PocketPay.gray.opacity(0.25 + 0.75 * Double(i) / 7))
                        .frame(width: 2.6 * 15 / 24.6, height: 7 * 15 / 24)
                        .offset(y: -(12 - 2 - 3.5) * 15 / 24)
                        .rotationEffect(.degrees(Double(i + step) * 45))
                }
            }
            .frame(width: 15, height: 15)
        }
        .accessibilityHidden(true)
    }
}
