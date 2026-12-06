import ClasifyCore
import SwiftUI

/// Paid flow, spec D (Jason 02:00 JST 12-07, Pocket-Full card DC.1 part D): the pay screen in a
/// launch build. The box in a white glow, one line, and the "Join myPod" pill; in place, the wait
/// for the browser, "It's yours.", and the account with its three Macs. Points are the mockup's,
/// from the screen's top; this view starts under the title bar, so each top is less `top`.
/// Center or a click on the pill or the foot sends `.select`; the reducer decides.
struct PocketPay: View {
    let state: AppState
    let input: (Action) -> Void

    @Environment(\.animationTime) private var fixedTime
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The title bar with its line: the mockup's tops count from the screen's top.
    static let top: CGFloat = 19
    /// The hint "Press center button to join" fades in over 0.4 s, 1.9 s after the screen opens,
    /// as Hello's text after its glow (spec D, Jason 01:34 JST 12-07).
    static let hintAt = 1.9, hintFade = 0.4
    /// Spec D: the steps change by fading through empty: 0.13 s out, 0.12 s empty, 0.13 s in.
    static let fadeOut = 0.13, fadeGap = 0.12

    static let ink = Color(hex: 0x1b1f24), gray = Color(hex: 0x5d6772)

    var body: some View {
        ZStack(alignment: .top) {
            step
                .id(state.payStep)
                .transition(stepFade)
        }
        .frame(width: Pocket.screenWidth, height: Pocket.screenHeight - Self.top, alignment: .top)
        .animation(reduceMotion ? nil : .default, value: state.payStep)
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
        case .join, .failed, .waiting, .macs: hero
        }
    }

    /// The box, the line, and under it the pill, the wait or the three Macs' words.
    private var hero: some View {
        let words = Labels.payWords(state)
        return ZStack(alignment: .top) {
            box.offset(y: 23 - Self.top)
            Text(words.line)
                .font(.helvetica(13, bold: true))
                .kerning(-0.1)
                .foregroundStyle(Self.ink)
                .frame(width: Pocket.screenWidth)
                .offset(y: 147 - Self.top)
            switch state.payStep {
            case .join, .failed: pill.offset(y: 171 - Self.top)
            case .waiting: wait(words.under).offset(y: 171 - Self.top)
            case .macs, .joined:
                Text(words.under)
                    .font(.helvetica(10.5))
                    .foregroundStyle(Self.gray)
                    .multilineTextAlignment(.center)
                    .lineSpacing(1)
                    .frame(width: 250)
                    .offset(y: 167 - Self.top)
            }
            if state.payStep == .join { hint }
            if !words.foot.isEmpty { foot(words.foot, tappable: state.payStep != .failed) }
        }
        .frame(width: Pocket.screenWidth, height: Pocket.screenHeight - Self.top, alignment: .top)
    }

    /// The box picture, 106 points tall, in a white glow 263 x 169 (white .95, .55 at 45%, then
    /// none), lifted 2%. The area is 123 points tall from the screen's 23.
    private var box: some View {
        ZStack(alignment: .top) {
            EllipticalGradient(stops: [
                .init(color: .white.opacity(0.95), location: 0), .init(color: .white.opacity(0.55), location: 0.45),
                .init(color: .white.opacity(0), location: 1),
            ])
            .frame(width: 263, height: 169)
            .offset(y: (123 - 169) / 2 - 169 * 0.02)
            if let image = Self.art {
                Image(platformImage: image).resizable().interpolation(.high).scaledToFit()
                    .frame(height: 106)
                    .offset(y: 10)
                    .accessibilityLabel("myPod in its box")
            }
        }
        .frame(width: Pocket.screenWidth, height: 123, alignment: .top)
    }

    @MainActor static let art = PocketAbout.art("pay-box")

    /// "Join myPod": 127 x 25, radius 13, blue gloss with its top light and a soft blue shadow.
    private var pill: some View {
        Text("Join myPod")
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

    /// "Press center button to join", as Hello's: 11 points, 8 from the bottom. It fades in once.
    private var hint: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: fixedTime != nil)) { context in
            let t = (fixedTime ?? context.date.timeIntervalSinceReferenceDate) - state.payOpenedAt
            Text("Press center button to join")
                .font(.helvetica(11))
                .foregroundStyle(Self.gray)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 8)
                .opacity(min(max((t - Self.hintAt) / Self.hintFade, 0), 1))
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
            Text(words.line).font(.helvetica(17, bold: true)).kerning(-0.2).foregroundStyle(Self.ink).padding(.top, 10)
            Text(words.under).font(.helvetica(11)).foregroundStyle(Self.gray).padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 11)
    }
}

/// Spec D's spinner: 8 rounded bars #5d6772, from 0.25 to full, turning in 8 steps every 0.8 s.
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
