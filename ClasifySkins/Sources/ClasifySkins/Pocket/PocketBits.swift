#if os(macOS)
import AppKit
#else
import UIKit  // CLA-202
#endif
import ClasifyCore
import QuartzCore  // move-120 plan 3: the move clock's time
import SwiftUI

/// A first-time hint's tip (card BA, change 195), in the toast look, 16 points above the
/// screen's bottom. On Now Playing it sits 15 points up, in the time bar's place, and the
/// play/pause or next mark shows in white as on the wheel. It fades in over 0.4 s from
/// `from`, and out over the last 0.4 s of its 10 s. When the action is done, it goes at once.
/// A tour tip (card BA.1) waits for its press, so it does not fade out. With Reduce Motion,
/// nothing fades.
struct HintTip: View {
    let hint: Hint
    let from: Double
    /// On Now Playing, so the tip takes the time bar's place.
    var onNow = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.animationTime) private var fixedTime
    @Environment(\.pocketMeasures.effectInterval) private var effectInterval
    /// CLA-305: on Now Playing the tip rides with the bottom row.
    @Environment(\.pocketMeasures.nowRowLift) private var nowRowLift

    var body: some View {
        TimelineView(.animation(minimumInterval: effectInterval ?? 1.0 / 30, paused: reduceMotion || fixedTime != nil)) { context in
            let t = (fixedTime ?? context.date.timeIntervalSinceReferenceDate) - from
            let words = Labels.hintTip(hint)
            PocketScreen.toastBox(bottom: Self.bottom(hint, onNow: onNow) + (onNow ? nowRowLift : 0)) {
                HStack(spacing: 4) {
                    Text(words.lead).pocketFont(Pocket.toastType)
                    if let mark = words.mark {
                        // The wheel's marks at 7 points tall.
                        IconView(mark, width: mark == .playPause ? 17.5 : 13.3, height: 7)
                        Text(words.rest).pocketFont(Pocket.toastType)
                    }
                }
            }
            .opacity(reduceMotion ? 1 : Self.opacity(at: t, ends: !hint.isTour))
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Labels.hintTip(hint).spoken)
    }

    /// The tip's bottom edge above the screen's bottom: 16 pt as a toast, 15 pt in the time
    /// bar's place. Card CE look A's menu bar label is a toast on a menu or list (Jason
    /// 15:49 JST 11-21, "match exactly"), and like Next on Now Playing.
    static func bottom(_ hint: Hint, onNow: Bool) -> CGFloat {
        hint == .menu || hint == .tourPlay || (hint == .tourMenuBar && !onNow) ? 16 : 15
    }

    /// The tip's opacity `t` seconds after it starts.
    static func opacity(at t: Double, ends: Bool = true) -> Double {
        max(0, min(1, t / 0.4, ends ? (AppState.hintTipTime - t) / 0.4 : 1))
    }
}

/// A screen with no list: a spinner, a title and a line of help.
struct MessageView: View {
    let message: Labels.Message
    @Environment(\.pocketPalette) private var palette

    var body: some View {
        VStack(spacing: 8) {
            if message.spinner { Spinner() }
            Text(message.title).pocketFont(14, bold: true)
            if !message.body.isEmpty {
                SharpText { b in Text(message.body).font(.helvetica(11 * b)).lineSpacing(2 * b) }
                    .foregroundStyle(palette.messageDetail)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 18)
    }
}

/// The mockup's spinner: a gray ring with a dark top quarter that turns every 0.8 s.
struct Spinner: View {
    @Environment(\.pocketPalette) private var palette
    var body: some View {
        TimelineView(.animation) { context in
            let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.8) / 0.8
            ZStack {
                Circle().stroke(palette.spinnerRing, lineWidth: 2)
                Circle().trim(from: 0.625, to: 0.875).stroke(palette.spinnerArc, lineWidth: 2)
            }
            .rotationEffect(.degrees(turn * 360))
        }
        .frame(width: 20, height: 20)  // with the 2 point ring: 22 points, as CSS content-box gives
        .padding(1)
        .accessibilityHidden(true)
    }
}
