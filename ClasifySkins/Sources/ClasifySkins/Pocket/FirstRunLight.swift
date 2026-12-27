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
    /// The color of the center hint and the tour hints. `white` is the built cool white. On a white
    /// wheel it cannot be seen, so `blue` has the colors of the built blue hints (`GlowingLabel`):
    /// label #3f8de0, glow #5aa3f0 (CLA-408, Designer 2). When, how strong and the breath: the same.
    enum Hint: String, Sendable {
        case white, blue

        /// The center light and its wrap, and the glow of a tour hint's `layer`.
        var light: (r: Double, g: Double, b: Double) { self == .white ? FirstRunLight.color : Self.blueGlow }
        func glow(_ layer: (Double, Double, Double)) -> (Double, Double, Double) { self == .white ? layer : Self.blueGlow }
        /// A tour hint's copy of its label.
        var copy: (r: Double, g: Double, b: Double) { self == .white ? (1, 1, 1) : (63.0 / 255, 141.0 / 255, 224.0 / 255) }
        private static let blueGlow = (r: 90.0 / 255, g: 163.0 / 255, b: 240.0 / 255)
    }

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
    /// The Play hint's white copy: a fixed glow, the mock's CSS `drop-shadow` chain 1.6 px
    /// rgba(207,230,255,.85), 5 px rgba(159,208,255,.6), 10 px alpha .3 (mock wheel units).
    /// A CSS drop-shadow blur B is a Gaussian with deviation B (measured in Chromium, 13:55 JST
    /// 12-18). SwiftUI's `.shadow` is narrower (deviation about radius / 2, macOS probe) and its
    /// 8-bit tail shows rings at 4x contrast, so the glow is drawn once on the CPU (`playGlow`).
    static let playShadows: [(blur: Double, opacity: Double, rgb: (Double, Double, Double))] = [
        (1.6, 0.85, (207 / 255, 230 / 255, 1)),
        (5, 0.6, (159 / 255, 208 / 255, 1)),
        (10, 0.3, (159 / 255, 208 / 255, 1)),
    ]

    /// The room the Play glow needs around the label, in points: 3.2 deviations of the widest
    /// layer, plus the chain's two other layers.
    static func playPad(unit: CGFloat) -> CGFloat { CGFloat(3.2 * (10 + 5 + 1.6)) * unit }

    /// `values` (`width` x `height`, rows from the top) blurred by a Gaussian with deviation
    /// `sigma` pixels, edges as 0. Three box blurs whose widths give that deviation (a close
    /// Gaussian; the cost does not grow with `sigma`, so the glow draws in a few milliseconds).
    static func blurred(_ values: [Double], width: Int, height: Int, sigma: Double) -> [Double] {
        guard sigma > 0 else { return values }
        let ideal = (12 * sigma * sigma / 3 + 1).squareRoot()
        var low = Int(ideal)
        if low % 2 == 0 { low -= 1 }
        let lows = Int(((12 * sigma * sigma - Double(3 * low * low + 12 * low + 9)) / Double(-4 * low - 4)).rounded())
        var out = values
        for pass in 0..<3 {
            let reach = ((pass < lows ? low : low + 2) - 1) / 2
            box(&out, count: height, length: width, step: 1, stride: width, reach: reach)  // rows
            box(&out, count: width, length: height, step: width, stride: 1, reach: reach)  // columns
        }
        return out
    }

    /// A box blur of `reach` pixels each side along `count` lines of `length` values.
    private static func box(_ v: inout [Double], count: Int, length: Int, step: Int, stride: Int, reach: Int) {
        guard reach > 0 else { return }
        let scale = 1 / Double(2 * reach + 1)
        var line = [Double](repeating: 0, count: length)
        for n in 0..<count {
            let start = n * stride
            var sum = 0.0
            for k in 0..<min(reach, length) { sum += v[start + k * step] }
            for i in 0..<length {
                if i + reach < length { sum += v[start + (i + reach) * step] }
                if i - reach - 1 >= 0 { sum -= v[start + (i - reach - 1) * step] }
                line[i] = sum * scale
            }
            for i in 0..<length { v[start + i * step] = line[i] }
        }
    }

    /// The Play hint's white copy with its glow, drawn once: `mask` is the label's alpha
    /// (`width` x `height` pixels at `scale`, rows from the top, the label centred with
    /// `playPad` points around it). Each CSS drop-shadow goes under what is drawn so far, as in
    /// the mock. Premultiplied, with the fine noise; 0 where the glow is 0.
    static func playGlow(mask: [Double], width: Int, height: Int, scale: CGFloat, unit: CGFloat, hint: Hint = .white) -> CGImage? {
        let copy = hint.copy
        var r = mask.map { $0 * copy.r }, g = mask.map { $0 * copy.g }, b = mask.map { $0 * copy.b }, a = mask
        for layer in playShadows {
            let shadow = blurred(a, width: width, height: height, sigma: layer.blur * Double(unit * scale))
            let rgb = hint.glow(layer.rgb)
            for i in 0..<a.count {
                let under = shadow[i] * layer.opacity * (1 - a[i])
                r[i] += rgb.0 * under; g[i] += rgb.1 * under; b[i] += rgb.2 * under
                a[i] += under
            }
        }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                // The tail rule at 1 level: the blur's far tail (far under 1 level) is 0, and
                // the glow grows from there with no step, so the noise does not speckle it.
                let i = y * width + x, alpha = min(1, a[i]), cut = SoftGlow.tail(alpha, cut: 1.0 / 255)
                guard cut > 0 else { continue }
                let keep = cut / alpha, la = SoftGlow.level(cut, x: x, y: y)
                guard la > 0 else { continue }
                bytes[i * 4] = min(la, SoftGlow.level(min(1, r[i]) * keep, x: x, y: y))
                bytes[i * 4 + 1] = min(la, SoftGlow.level(min(1, g[i]) * keep, x: x, y: y))
                bytes[i * 4 + 2] = min(la, SoftGlow.level(min(1, b[i]) * keep, x: x, y: y))
                bytes[i * 4 + 3] = la
            }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// The Play glow for a label drawn by `label` in a `size` point frame: its mask comes from
    /// `ImageRenderer`, then `playGlow`. Drawn once per label `key`, size, unit and scale: Prev and
    /// Next have the same size but not the same shape.
    @MainActor static func playGlow(size: CGSize, unit: CGFloat, scale: CGFloat, key name: String,
                                    text: TextLook = TextLook(), hint: Hint = .white, label: some View) -> CGImage? {
        guard size.width > 0, size.height > 0 else { return nil }
        let key = "play-\(name)-\(size.width)x\(size.height)-\(unit)-\(scale)-\(text)-\(hint)"
        if let drawn = images[key] { return drawn }
        guard let shape = labelMask(size: size, pad: playPad(unit: unit), scale: scale, text: text, label: label) else { return nil }
        let drawn = playGlow(mask: shape.mask, width: shape.width, height: shape.height, scale: scale, unit: unit, hint: hint)
        images[key] = drawn
        return drawn
    }

    /// The label's white copy as a mask, 0 to 1, in a `size` point frame with `pad` points around.
    /// The copy takes its own size (`fixedSize`), centered in the frame: in a frame a hair
    /// narrower than the text, `Text` cuts the word ("ME…" over MENU in build 129).
    /// It is laid out with the screen's text settings (`text`), as the label under it.
    @MainActor static func labelMask(size: CGSize, pad: CGFloat, scale: CGFloat, text: TextLook = TextLook(),
                                     label: some View) -> (mask: [Double], width: Int, height: Int)? {
        let copy = label.foregroundStyle(.white).fixedSize().frame(width: size.width, height: size.height).padding(pad)
            .environment(\.displayScale, scale)
            .environment(\.dynamicTypeSize, text.size)
            .environment(\.legibilityWeight, text.weight)
        let renderer = ImageRenderer(content: copy)
        renderer.scale = scale
        guard let shape = renderer.cgImage else { return nil }
        let w = shape.width, h = shape.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        guard let context = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(shape, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ((0..<w * h).map { Double(bytes[$0 * 4 + 3]) / 255 }, w, h)
    }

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
    @MainActor static func cached(button: CGFloat, scale: CGFloat, wrap: Bool = false, hint: Hint = .white) -> CGImage? {
        let key = "\(wrap)-\(button)-\(scale)-\(hint)"
        if let drawn = images[key] { return drawn }
        let drawn = wrap ? wrapImage(button: button, scale: scale, hint: hint) : image(button: button, scale: scale, hint: hint)
        images[key] = drawn
        return drawn
    }

    /// The light for a button of radius `button` points, at `scale` pixels a point: 2 x 65
    /// mock points across, color `hint.light`, alpha from `alpha(r:)`. Drawn once by
    /// `SoftGlow.radial` (curve plus fine noise, 0 where the curve is 0); the view only changes
    /// its opacity and scale.
    static func image(button: CGFloat, scale: CGFloat, hint: Hint = .white) -> CGImage? {
        let k = Double(button) / mockButton, color = hint.light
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
    static func wrapImage(button: CGFloat, scale: CGFloat, hint: Hint = .white) -> CGImage? {
        let color = hint.light
        return SoftGlow.radial(radius: button, scale: scale, red: color.r, green: color.g, blue: color.b) { r in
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
    var hint = FirstRunLight.Hint.white
    @Environment(\.animationTime) private var fixedTime
    @Environment(\.displayScale) private var displayScale
    @Environment(\.pocketMeasures.effectInterval) private var effectInterval

    var body: some View {
        let side = 2 * FirstRunLight.end * radius / FirstRunLight.mockButton
        let image = FirstRunLight.cached(button: radius, scale: displayScale, hint: hint)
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
    var hint = FirstRunLight.Hint.white
    @Environment(\.animationTime) private var fixedTime
    @Environment(\.pocketMeasures.effectInterval) private var effectInterval

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let image = FirstRunLight.cached(button: radius, scale: displayScale, wrap: true, hint: hint)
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

/// The iPhone's tour hints on the wheel (spec section 3; MENU and Next: Jason 07:27 JST 12-18): the
/// label as built, and over it a white copy with a fixed glow whose opacity breathes from time `from`.
struct PlayHintLabel<Label: View>: View {
    let from: Double
    let base: Color
    /// Points per mock wheel unit (the wheel's size / 225), as the labels.
    let unit: CGFloat
    /// Which label: the drawn glow is kept per label.
    let key: String
    var hint = FirstRunLight.Hint.white
    let label: Label
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.animationTime) private var fixedTime
    @Environment(\.displayScale) private var displayScale
    @Environment(\.pocketMeasures.effectInterval) private var effectInterval

    var body: some View {
        label.foregroundStyle(base)
            .overlay {
                GeometryReader { frame in
                    let pad = FirstRunLight.playPad(unit: unit)
                    if let glow = FirstRunLight.playGlow(size: frame.size, unit: unit, scale: displayScale, key: key,
                                                             text: .init(size: dynamicTypeSize, weight: legibilityWeight), hint: hint, label: label) {
                        TimelineView(.animation(minimumInterval: effectInterval, paused: reduceMotion || fixedTime != nil)) { context in
                            Image(decorative: glow, scale: displayScale)
                                .resizable()
                                .frame(width: frame.size.width + 2 * pad, height: frame.size.height + 2 * pad)
                                .opacity(FirstRunLight.play(at: (fixedTime ?? context.date.timeIntervalSinceReferenceDate) - from,
                                                            reduceMotion: reduceMotion))
                        }
                        .offset(x: -pad, y: -pad)
                    }
                }
            }
            .allowsHitTesting(false)
    }
}

/// The screen's text settings that change how a label lays out: the copy of a hint label is laid
/// out with the same ones (`FirstRunLight.labelMask`).
struct TextLook: Equatable, CustomStringConvertible {
    var size: DynamicTypeSize = .large
    var weight: LegibilityWeight? = nil
    var description: String { "\(size)-\(weight.map { "\($0)" } ?? "none")" }
}
