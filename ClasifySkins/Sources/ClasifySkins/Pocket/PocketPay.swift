import ClasifyCore
import SwiftUI

/// Paid flow: the pay screen in a launch build. Pay screen D1, one screen for every case (Jason
/// "D1 for all" 13:34 JST 12-08, spec design-review/paid-flow/pay-screen-D1-spec.md): every
/// step on a dark stage under a spotlight. One square: the cover of the song that waits, or the
/// default album art; one line, and the "Join myPod" pill. In place: the wait for the browser
/// and "It's yours.". Points are the spec's, in this view's frame under the title bar.
/// Center or a click on the pill or the foot sends `.select`; the reducer decides.
struct PocketPay: View {
    let state: AppState
    let input: (Action) -> Void

    @Environment(\.animationTime) private var fixedTime
    @Environment(\.pocketMeasures.effectInterval) private var effectInterval
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.artwork) private var artwork
    @Environment(\.pocketMeasures.screenHeight) private var screenHeight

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

    /// The cover: 94 x 94, centered, from 11; its base is at 105.
    static let side: CGFloat = 94, coverTop: CGFloat = 11, base: CGFloat = 105
    /// The cool light of the stage, rgba(190, 215, 240).
    static func light(_ opacity: Double) -> Color { Color(red: 190 / 255, green: 215 / 255, blue: 240 / 255, opacity: opacity) }

    /// The stage (D1): an ellipse 170 x 110 (radii) at (50%, 38%): #3d4c5e, #19212a at 58%,
    /// #07090c; a spotlight from above; the floor below the base; a pool of light; the horizon.
    private var stage: some View {
        let mid = Pocket.screenWidth / 2
        return ZStack(alignment: .topLeading) {
            Color(hex: 0x07090c)
            EllipticalGradient(stops: [
                .init(color: Color(hex: 0x3d4c5e), location: 0), .init(color: Color(hex: 0x19212a), location: 0.58),
                .init(color: Color(hex: 0x07090c), location: 1),
            ])
            .frame(width: 340, height: 220)
            .offset(x: mid - 170, y: height * 0.38 - 110)
            // The spotlight: a trapezoid 160 wide from -30 to the base + 10, its top 40% to 60%.
            Spotlight()
                .fill(LinearGradient(stops: [
                    .init(color: Self.light(0), location: 0), .init(color: Self.light(0.10), location: 0.35),
                    .init(color: Self.light(0.03), location: 1),
                ], startPoint: .top, endPoint: .bottom))
                .frame(width: 160, height: Self.base + 10 + 30)
                .blur(radius: 10)
                .offset(x: mid - 80, y: -30)
            // The floor, from the base to the bottom.
            LinearGradient(stops: [
                .init(color: Color(red: 5 / 255, green: 7 / 255, blue: 10 / 255, opacity: 0), location: 0),
                .init(color: Color(red: 5 / 255, green: 7 / 255, blue: 10 / 255, opacity: 0.55), location: 0.4),
                .init(color: Color(red: 5 / 255, green: 7 / 255, blue: 10 / 255, opacity: 0.7), location: 1),
            ], startPoint: .top, endPoint: .bottom)
            .frame(width: Pocket.screenWidth, height: max(height - Self.base, 0))
            .offset(y: Self.base)
            // The pool of light: an ellipse 190 x 24 from the base - 10.
            EllipticalGradient(colors: [Self.light(0.22), Self.light(0)])
                .frame(width: 190, height: 24)
                .offset(x: mid - 95, y: Self.base - 10)
            // The horizon: 1 point, 240 wide, at the base.
            LinearGradient(colors: [.white.opacity(0), .white.opacity(0.05), .white.opacity(0)], startPoint: .leading, endPoint: .trailing)
                .frame(width: 240, height: 1)
                .offset(x: mid - 120, y: Self.base)
        }
        .frame(width: Pocket.screenWidth, height: height, alignment: .topLeading)
        .accessibilityHidden(true)
    }

    /// The spotlight's trapezoid: the top edge from 40% to 60% of the width, the bottom edge full.
    struct Spotlight: Shape {
        func path(in rect: CGRect) -> Path {
            Path { p in
                p.move(to: CGPoint(x: rect.minX + rect.width * 0.4, y: rect.minY))
                p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.6, y: rect.minY))
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
                p.closeSubpath()
            }
        }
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

    /// The square's picture: the cover of the song that waits, when it is in memory. No song, a
    /// song with no cover, or a cover that still loads: nil, the default album art (it turns to
    /// the cover when the cover arrives).
    static func cover(_ track: Track?, _ artwork: Artwork) -> CGImage? {
        track.flatMap { artwork.image(for: $0.coverID) }
    }

    /// The square, the line, and under it the pill or the wait.
    private var hero: some View {
        let words = Labels.payWords(state)
        return ZStack(alignment: .top) {
            square
            SharpText { b in Text(words.line).font(.helvetica(13 * b, bold: true)).kerning(-0.1 * b) }
                .foregroundStyle(state.payStep == .join ? .white : Self.line)
                .frame(width: Pocket.screenWidth)
                .offset(y: 128)
            switch state.payStep {
            case .join, .failed: pill(words.pill).offset(y: 152)
            case .waiting: wait(words.under).offset(y: 152)
            case .joined: EmptyView()  // "It's yours." has its own view
            }
            if state.features.storePurchase {
                if state.payStep == .join || state.payStep == .failed { restoreLine }
            } else if state.payStep == .join {
                hint(words.hint)
            }
            if !words.foot.isEmpty { foot(words.foot, tappable: state.payStep != .failed) }
        }
        .frame(width: Pocket.screenWidth, height: height, alignment: .top)
    }

    /// The square: the light behind it (an ellipse 200 x 150 on its center), the cover with its
    /// edge, glow and shadow, and its 16 point reflection from the base + 1. No song text.
    private var square: some View {
        let art = CoverArt(image: Self.cover(state.payTrack, artwork), notesSize: 41)
        return ZStack(alignment: .top) {
            EllipticalGradient(colors: [Self.light(0.30), Self.light(0)])
                .frame(width: 200, height: 150)
                .offset(y: Self.coverTop + Self.side / 2 - 75)
            Group {
                if art.image != nil {
                    art.frame(width: Self.side, height: Self.side)
                        .scaleEffect(x: 1, y: -1)
                        .frame(width: Self.side, height: 16, alignment: .top)
                        .clipped()
                        .mask(LinearGradient(stops: [
                            .init(color: .black, location: 0), .init(color: .black.opacity(0.25), location: 0.45),
                            .init(color: .clear, location: 1),
                        ], startPoint: .top, endPoint: .bottom))
                        .opacity(0.38)
                } else {
                    art.reflection(side: Self.side, height: 16)
                }
            }
            .offset(y: Self.base + 1)
            .accessibilityHidden(true)
            art.frame(width: Self.side, height: Self.side)
                .clipped()
                .overlay { Rectangle().strokeBorder(.white.opacity(0.45), lineWidth: 0.5) }
                .compositingGroup()  // Designer 2 on #629: only the square casts the glow and shadow, not the notes
                .shadow(color: Self.light(0.40), radius: 8)
                .shadow(color: .black.opacity(0.6), radius: 9, y: 10)
                .offset(y: Self.coverTop)
                .accessibilityLabel(state.payTrack.map { "Up next, \($0.title), \($0.artist)" } ?? "")
                .accessibilityHidden(state.payTrack == nil)
        }
        .frame(width: Pocket.screenWidth)
    }

    /// The pill: 127 x 25, radius 13, blue gloss with its top light and a soft blue shadow.
    private func pill(_ word: String) -> some View {
        // The store app (Designer 2, mock E2): with Restore selected, the pill is outlined, so
        // only one thing looks selected.
        let outlined = state.features.storePurchase && state.top.sel == AppState.payRestoreRow
        return Text(word)
            .pocketFont(12, bold: true)
            .foregroundStyle(outlined ? Color(hex: 0xdfe6ed) : .white)
            .frame(width: 127, height: 25)
            .background {
                if outlined {
                    RoundedRectangle(cornerRadius: 13).fill(Color.white.opacity(0.07))
                        .overlay { RoundedRectangle(cornerRadius: 13).strokeBorder(Color.white.opacity(0.26), lineWidth: 1) }
                } else {
                    filledPill
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 13))
            .onTapGesture {
                // The store app: a click picks the button, also when the wheel is on Restore.
                if state.features.storePurchase { input(.wheel(-1)) }
                input(.select)
            }
            .accessibilityAddTraits(.isButton)
    }

    /// The pill's blue gloss with its top light and a soft blue shadow.
    private var filledPill: some View {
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

    /// The Mac App Store version: "Already bought it? Restore" in the hint's place, gray 11 pt,
    /// "Restore" brighter. Selected (the wheel's row 1): the whole line white and bold.
    /// PLACEHOLDER look until Jason OKs Designer 2's mock (section E). A click picks it.
    private var restoreLine: some View {
        let on = state.top.sel == AppState.payRestoreRow
        let words = Labels.payRestore
        let gray = Self.gray
        return SharpText { b in
            let ask = Text(words.ask).font(.helvetica(11 * b, bold: on)).foregroundStyle(on ? Color.white : gray)
            // Designer 2: with Join selected, "Restore" is bold and a little brighter (#d5dde5).
            let word = Text(words.word).font(.helvetica(11 * b, bold: true)).foregroundStyle(on ? Color.white : Color(hex: 0xd5dde5))
            Text("\(ask)\(word)")
        }
            .padding(.horizontal, 10).padding(.vertical, 3)
            .contentShape(Rectangle())
            .onTapGesture { input(.wheel(1)); input(.select) }  // row 1, then the press
            .accessibilityAddTraits(.isButton)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, 5)
    }

    /// The wait at the pill's place: the 8-bar spinner and its word, 7 points apart.
    private func wait(_ word: String) -> some View {
        HStack(spacing: 7) {
            BarSpinner()
            Text(word).pocketFont(12, weight: .semibold).foregroundStyle(Self.gray)
        }
        .frame(width: Pocket.screenWidth, height: 25)
    }

    /// The foot: "Cancel" (a click cancels) or the error line, 10.5 points. Its line box ends
    /// 9 from the bottom: the mock's container at 6 plus its 3 padding (Designer 2's check).
    private func foot(_ text: String, tappable: Bool) -> some View {
        Text(text)
            .pocketFont(10.5)
            .foregroundStyle(Self.gray)
            .padding(.horizontal, 10).padding(.vertical, 3)
            .contentShape(Rectangle())
            .onTapGesture { if tappable { input(.select) } }
            .frame(maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, 6)
    }

    /// The hint, 11 points, 8 from the bottom: "One payment. Yours to keep." at once; the
    /// refund line's "Press center button to join" fades in once, as built.
    private func hint(_ text: String) -> some View {
        TimelineView(.animation(minimumInterval: effectInterval ?? 1.0 / 30, paused: fixedTime != nil || !state.payRejoin)) { context in
            let t = (fixedTime ?? context.date.timeIntervalSinceReferenceDate) - state.payOpenedAt
            Text(text)
                .pocketFont(11)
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
            SharpText { b in Text(words.line).font(.helvetica(17 * b, bold: true)).kerning(-0.2 * b) }
                .foregroundStyle(Self.line).padding(.top, 10)
            Text(words.under).pocketFont(11).foregroundStyle(Self.gray).padding(.top, 4)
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
