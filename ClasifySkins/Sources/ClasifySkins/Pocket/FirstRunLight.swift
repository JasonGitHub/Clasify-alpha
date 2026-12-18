import CoreGraphics
import SwiftUI

/// iPhone first run version 2, spec section 3 (mock chip 6, `mock-chip6-app.js`): the cool white
/// light behind the center button, its soft wrap on the button edge, the breath, and the Play
/// hint on the main menu. Look only: when each shows and stops is as built. The Mac keeps the
/// blue `CenterGlow` and `GlowingLabel`.
///
/// Glow rules (spec): the light is drawn ONCE at a fixed radius, as one smooth curve with fine
/// noise, in float, with a tail to 0. Over time only its opacity and its scale change.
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
    /// The Play hint's white copy: a fixed glow, 1.6 pt rgba(207,230,255,.85), 5 pt
    /// rgba(159,208,255,.6), 10 pt alpha .3.
    static let playShadows: [(radius: CGFloat, opacity: Double, color: Color)] = [
        (1.6, 0.85, Color(red: 207 / 255, green: 230 / 255, blue: 1)),
        (5, 0.6, Color(red: 159 / 255, green: 208 / 255, blue: 1)),
        (10, 0.3, Color(red: 159 / 255, green: 208 / 255, blue: 1)),
    ]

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

    /// The drawn lights, by button radius and pixel scale: each is drawn once.
    @MainActor private static var images: [String: CGImage] = [:]

    @MainActor static func cached(button: CGFloat, scale: CGFloat) -> CGImage? {
        let key = "\(button)-\(scale)"
        if let drawn = images[key] { return drawn }
        let drawn = image(button: button, scale: scale)
        images[key] = drawn
        return drawn
    }

    /// The light for a button of radius `button` points, at `scale` pixels a point: a square
    /// of 2 x 65 mock points, color rgb(205,228,255), alpha from `alpha(r:)` plus fine noise
    /// (+-0.9 level, fixed seed), drawn in 32-bit float. Drawn once; the view only changes its
    /// opacity and scale.
    static func image(button: CGFloat, scale: CGFloat) -> CGImage? {
        let k = Double(button) / mockButton
        let n = Int((2 * end * k * Double(scale)).rounded(.up))
        guard n > 0, let space = CGColorSpace(name: CGColorSpace.extendedSRGB) else { return nil }
        var pixels = [Float](repeating: 0, count: n * n * 4)
        var seed: UInt64 = 7
        func random() -> Double {  // a fixed sequence: the same picture every time
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 11) / Double(1 << 53)
        }
        let mid = Double(n) / 2, perPoint = k * Double(scale)
        for y in 0..<n {
            for x in 0..<n {
                let r = hypot(Double(x) + 0.5 - mid, Double(y) + 0.5 - mid) / perPoint
                var a = alpha(r: r)
                if a > 0 { a = min(1, max(0, a + (random() + random() - 1) * 0.9 / 255)) }
                let o = (y * n + x) * 4
                // Premultiplied.
                pixels[o] = Float(color.r * a); pixels[o + 1] = Float(color.g * a); pixels[o + 2] = Float(color.b * a)
                pixels[o + 3] = Float(a)
            }
        }
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.floatComponents.rawValue
            | CGBitmapInfo.byteOrder32Little.rawValue)
        guard let provider = CGDataProvider(data: Data(bytes: pixels, count: pixels.count * 4) as CFData) else { return nil }
        return CGImage(width: n, height: n, bitsPerComponent: 32, bitsPerPixel: 128, bytesPerRow: n * 16, space: space,
                       bitmapInfo: info, provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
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

    var body: some View {
        TimelineView(.animation(minimumInterval: effectInterval, paused: fixedTime != nil)) { context in
            Circle()
                .fill(RadialGradient(
                    stops: FirstRunLight.wrapStops.map {
                        .init(color: Color(red: FirstRunLight.color.r, green: FirstRunLight.color.g, blue: 1, opacity: $0.1), location: $0.0)
                    },
                    center: .center, startRadius: 0, endRadius: radius))
                .opacity(FirstRunLight.center(at: (fixedTime ?? context.date.timeIntervalSinceReferenceDate) - from).wrap)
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
    let label: Label
    @Environment(\.animationTime) private var fixedTime
    @Environment(\.pocketMeasures.effectInterval) private var effectInterval

    var body: some View {
        ZStack {
            label.foregroundStyle(base)
            TimelineView(.animation(minimumInterval: effectInterval, paused: fixedTime != nil)) { context in
                label
                    .foregroundStyle(.white)
                    .shadow(color: FirstRunLight.playShadows[0].color.opacity(FirstRunLight.playShadows[0].opacity), radius: FirstRunLight.playShadows[0].radius)
                    .shadow(color: FirstRunLight.playShadows[1].color.opacity(FirstRunLight.playShadows[1].opacity), radius: FirstRunLight.playShadows[1].radius)
                    .shadow(color: FirstRunLight.playShadows[2].color.opacity(FirstRunLight.playShadows[2].opacity), radius: FirstRunLight.playShadows[2].radius)
                    .opacity(FirstRunLight.play(at: (fixedTime ?? context.date.timeIntervalSinceReferenceDate) - from))
            }
        }
        .allowsHitTesting(false)
    }
}
