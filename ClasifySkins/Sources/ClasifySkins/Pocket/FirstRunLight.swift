import SwiftUI

/// iPhone first run version 2, spec section 3 (mock chip 6, `mock-chip6-app.js`): the cool white
/// light behind the center button, its soft wrap on the button edge, the breath, and the Play
/// hint on the main menu. Look only: when each shows and stops is as built. The Mac keeps the
/// blue `CenterGlow` and `GlowingLabel`.
///
/// Glow rules (spec): the light is drawn ONCE at a fixed radius, as one smooth curve with fine
/// noise (`SoftGlow.radial`), with a tail to 0. Over time only its opacity and scale change.
enum FirstRunLight {
    /// The color: cool white rgb(205, 228, 255).
    static let color = (r: 205.0 / 255, g: 228.0 / 255, b: 1.0)
    /// The mock's button radius (80.325 / 2): the light's r values are in its points.
    static let mockButton = 80.325 / 2
    /// The light ends at r 65 (mock points).
    static let end = 65.0
    /// `__breath`: the period, 1.7 s in, 2.6 s out.
    static let period = 4.3, breathIn = 1.7, breathOut = 2.6
    /// The fade in, which multiplies the light, the wrap and the Play hint.
    static let fadeIn = 0.6
    /// The wrap on the button edge: radial, (part of the radius, alpha).
    static let wrapStops: [(Double, Double)] = [(0.8, 0), (0.9, 0.06), (0.97, 0.2), (1, 0.34)]
    /// The Play hint's white copy: a fixed glow, the mock's CSS `drop-shadow` 1.6 px
    /// rgba(207,230,255,.85), 5 px rgba(159,208,255,.6), 10 px alpha .3 (mock wheel units).
    static let playShadows: [(radius: CGFloat, opacity: Double, color: Color)] = [
        (1.6, 0.85, Color(red: 207 / 255, green: 230 / 255, blue: 1)),
        (5, 0.6, Color(red: 159 / 255, green: 208 / 255, blue: 1)),
        (10, 0.3, Color(red: 159 / 255, green: 208 / 255, blue: 1)),
    ]

    /// SwiftUI's `.shadow(radius:)` per CSS `drop-shadow` blur length. Measured (CTO review,
    /// 13:55 JST 12-18): CSS `drop-shadow(0 0 B)` is a Gaussian with sigma = B in Chromium;
    /// SwiftUI's radius r gives sigma = about r / 2 (macOS CI probe: r 10 -> 5.4, r 5 -> 3.3).
    static let shadowPerCSS: CGFloat = 2

    /// The breath `v`, 0 to 1, `t` seconds from the start: cosine eased in 1.7 s, out in 2.6 s.
    static func breath(_ t: Double) -> Double {
        guard t >= 0 else { return 0 }
        let phase = t.truncatingRemainder(dividingBy: period)
        return phase < breathIn ? 0.5 - 0.5 * cos(.pi * phase / breathIn) : 0.5 + 0.5 * cos(.pi * (phase - breathIn) / breathOut)
    }

    /// The light's alpha at `r` mock points from the button centre, at full strength.
    static func alpha(r: Double) -> Double {
        guard r < end else { return 0 }
        let u = min(1, max(0, (r - 50) / 15))
        return exp(-max(0, r - 38.5) / 5.6) * (1 - u * u * (3 - 2 * u))
    }

    /// The center hint `t` seconds after it shows: the light's opacity and reach (its scale),
    /// and the wrap's opacity.
    static func center(at t: Double) -> (light: Double, reach: Double, wrap: Double) {
        let v = breath(t), fade = min(1, max(0, t / fadeIn))
        return (fade * (0.42 + 0.58 * v), 0.955 + 0.085 * v, fade * (0.4 + 0.6 * v))
    }

    /// The Play hint's opacity `t` seconds after it shows.
    static func play(at t: Double) -> Double {
        (0.3 + 0.7 * breath(t)) * min(1, max(0, t / fadeIn))
    }

    /// The Play hint's opacity: with Reduce Motion it holds still at full, as the built
    /// `GlowingLabel` did (Codex on #1017).
    static func play(at t: Double, reduceMotion: Bool) -> Double {
        reduceMotion ? 1 : play(at: t)
    }

    /// The drawn lights, by button radius and pixel scale: each is drawn once.
    @MainActor private static var images: [String: CGImage] = [:]

    /// The light (`wrap` false) or the wrap, drawn once per button radius and pixel scale.
    @MainActor static func cached(button: CGFloat, scale: CGFloat, wrap: Bool = false) -> CGImage? {
        let key = "\(wrap)-\(button)-\(scale)"
        if let drawn = images[key] { return drawn }
        let drawn = wrap ? wrapImage(button: button, scale: scale) : image(button: button, scale: scale)
        images[key] = drawn
        return drawn
    }

    /// The light for a button of radius `button` points, at `scale` pixels a point: 2 x 65
    /// mock points across, color rgb(205,228,255), alpha from `alpha(r:)`. Drawn once by
    /// `SoftGlow.radial` (curve plus fine noise, 0 where the curve is 0); the view only changes
    /// its opacity and scale.
    static func image(button: CGFloat, scale: CGFloat) -> CGImage? {
        let k = Double(button) / mockButton
        return SoftGlow.radial(radius: CGFloat(end * k), scale: scale, red: color.r, green: color.g, blue: color.b) { r in
            alpha(r: r / k)
        }
    }

    /// The wrap's alpha at part `f` of the button radius: the stops of `wrapStops`, joined
    /// straight (as the mock's CSS gradient); 0 inside 80 % and outside the button.
    static func wrap(_ f: Double) -> Double {
        guard f >= wrapStops[0].0, f <= 1 else { return 0 }
        for (a, b) in zip(wrapStops, wrapStops.dropFirst()) where f <= b.0 {
            return a.1 + (b.1 - a.1) * (f - a.0) / (b.0 - a.0)
        }
        return wrapStops[wrapStops.count - 1].1
    }

    /// The wrap for a button of radius `button` points, drawn once by `SoftGlow.radial`.
    static func wrapImage(button: CGFloat, scale: CGFloat) -> CGImage? {
        SoftGlow.radial(radius: button, scale: scale, red: color.r, green: color.g, blue: color.b) { r in
            wrap(r / Double(button))
        }
    }
}

/// The iPhone's center hint, part 1 (spec section 3): the light BEHIND the button, breathing
/// from time `from`. With `CenterWrap` in front, it replaces the blue disc and its border on the
/// phone.
struct CenterLight: View {
    let from: Double
    let radius: CGFloat
    @Environment(\.animationTime) private var fixedTime
    @Environment(\.displayScale) private var displayScale
    @Environment(\.pocketMeasures.effectInterval) private var effectInterval

    var body: some View {
        let side = 2 * FirstRunLight.end * radius / FirstRunLight.mockButton
        let image = FirstRunLight.cached(button: radius, scale: displayScale)
        TimelineView(.animation(minimumInterval: effectInterval, paused: fixedTime != nil)) { context in
            let now = FirstRunLight.center(at: (fixedTime ?? context.date.timeIntervalSinceReferenceDate) - from)
            if let image {
                Image(decorative: image, scale: displayScale)
                    .resizable()
                    .frame(width: side, height: side)
                    .scaleEffect(now.reach)
                    .opacity(now.light)
            }
        }
        .frame(width: radius * 2, height: radius * 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The iPhone's center hint, part 2: the soft wrap of the light ON the button edge (in front
/// of the button), breathing with the light.
struct CenterWrap: View {
    let from: Double
    let radius: CGFloat
    @Environment(\.animationTime) private var fixedTime
    @Environment(\.pocketMeasures.effectInterval) private var effectInterval

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let image = FirstRunLight.cached(button: radius, scale: displayScale, wrap: true)
        TimelineView(.animation(minimumInterval: effectInterval, paused: fixedTime != nil)) { context in
            if let image {
                Image(decorative: image, scale: displayScale)
                    .resizable()
                    .opacity(FirstRunLight.center(at: (fixedTime ?? context.date.timeIntervalSinceReferenceDate) - from).wrap)
            }
        }
        .frame(width: radius * 2, height: radius * 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The iPhone's Play hint on the main menu (spec section 3): the label as built, and over it a
/// white copy with a fixed glow whose opacity breathes from time `from`.
struct PlayHintLabel<Label: View>: View {
    let from: Double
    let base: Color
    /// Points per mock wheel unit (the wheel's size / 225), as the labels.
    let unit: CGFloat
    let label: Label
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.animationTime) private var fixedTime
    @Environment(\.pocketMeasures.effectInterval) private var effectInterval

    var body: some View {
        ZStack {
            label.foregroundStyle(base)
            TimelineView(.animation(minimumInterval: effectInterval, paused: reduceMotion || fixedTime != nil)) { context in
                label
                    .foregroundStyle(.white)
                    .shadow(color: FirstRunLight.playShadows[0].color.opacity(FirstRunLight.playShadows[0].opacity), radius: FirstRunLight.playShadows[0].radius * FirstRunLight.shadowPerCSS * unit)
                    .shadow(color: FirstRunLight.playShadows[1].color.opacity(FirstRunLight.playShadows[1].opacity), radius: FirstRunLight.playShadows[1].radius * FirstRunLight.shadowPerCSS * unit)
                    .shadow(color: FirstRunLight.playShadows[2].color.opacity(FirstRunLight.playShadows[2].opacity), radius: FirstRunLight.playShadows[2].radius * FirstRunLight.shadowPerCSS * unit)
                    .opacity(FirstRunLight.play(at: (fixedTime ?? context.date.timeIntervalSinceReferenceDate) - from, reduceMotion: reduceMotion))
            }
        }
        .allowsHitTesting(false)
    }
}
