import ClasifyCore
import SwiftUI

extension ClickWheel {
    /// CLA-202: a flat wheel's colors.
    struct Flat: Equatable {
        var ring: [Color], center: [Color], label: Color
        /// CLA-408, CLA-445: the wheel of a metal shell, drawn as the Mac's (`BLRing`) in `top`.
        var flush = false
        /// CLA-408: a center button of the shell's metal. Nil: the built black one (`center`).
        var metal: Metal?
        /// CLA-467: the White body's center button and edge line, in place of the built ones.
        var whiteCenter = false, whiteEdge = false
        /// CLA-408: the color of the center hint light and the tour hints.
        var hint = FirstRunLight.Hint.white
        /// CLA-444: the wheel's top color, which the press and turn shades come from (`PressShade`).
        var top: UInt32 = 0x242424

        /// Whether a wheel of color `rgb` is light: a luminance above 0.6 (the spec's formula).
        /// White is; today's Silver wheel, 0.52, is not. A light wheel has blue hints.
        static func isLight(_ rgb: UInt32) -> Bool {
            func part(_ shift: UInt32) -> Double { pow(Double((rgb >> shift) & 0xff) / 255, 2.2) }
            return 0.2126 * part(16) + 0.7152 * part(8) + 0.0722 * part(0) > 0.6
        }

        /// CLA-445: the center button of the Mac's black or silver body (`BLCenter`).
        enum Metal: Sendable { case black, silver }
        /// The iPhone body (E5) with idea 3 (Jason 15:36 JST 12-12, Designer 2's values): ring
        /// #242424 to #181818, center #030303 to #0b0b0b, labels #999.
        static let phone = Flat(
            ring: [Color(hex: 0x242424), Color(hex: 0x181818)], center: [Color(hex: 0x030303), Color(hex: 0x0b0b0b)],
            label: Color(hex: 0x999999))
        /// The iPhone's Wheel setting (Designer 2's spec wheel-color-build-spec.md): only the ring's
        /// two colors and the labels change; the center, the edge lines, the tilt and the spots stay.
        /// Black, Burgundy, Midnight, Deep Blue: top = swatch x 1.07, bottom = swatch x 0.93.
        /// Silver, Red, Cosmic Orange (wheel-calm-build-spec.md, Jason 12:28 JST 12-18): Designer 3's
        /// calmer values, OKLab lightness and chroma lowered with the same hue, so the ring stays
        /// darker than the screen and less colorful than the selection bar.
        static func phone(color: WheelColor) -> Flat {
            let (top, bottom, label): (UInt32, UInt32, UInt32) = switch color {
            case .black: (0x242424, 0x181818, 0x999999)
            case .silver: (0xbabec1, 0xaeb2b4, 0x3a4047)
            case .red: (0x7c1211, 0x6d0609, 0xcdb8b6)
            case .burgundy: (0x521a23, 0x48161f, 0xb99aa0)
            case .midnight: (0x252d34, 0x21272e, 0x9aa3ad)
            case .deepBlue: (0x363b4f, 0x2e3345, 0xa3a9bb)
            case .cosmicOrange: (0xa75a26, 0x98501f, 0xf6ece4)
            }
            return Flat(ring: [Color(hex: top), Color(hex: bottom)], center: Self.phone.center, label: Color(hex: label), top: top)
        }
        /// CLA-408: the wheel, marks and center button of a Body build.
        static func phone(parts: BuildParts) -> Flat {
            let metal: Metal? = switch parts.center {
            case .built, .white: nil
            case .graphite: .black
            case .silver: .silver
            }
            let light = isLight(parts.wheel.top)
            return Flat(ring: [Color(hex: parts.wheel.top), Color(hex: parts.wheel.bottom)], center: Self.phone.center,
                        label: Color(hex: parts.marks), flush: parts.wheel.flush, metal: metal,
                        whiteCenter: parts.center == .white, whiteEdge: parts.wheel.whiteEdge,
                        hint: light ? .blue : .white, top: parts.wheel.top)
        }
        /// "Classic feel" (Jason 19:30 JST 12-12, Designer 2's values), in wheel units (225),
        /// so the labels grow with the wheel: MENU bold 14.4 with 0.61 letter spacing, and the
        /// prev, next and play glyphs at 1.02 times the classic's size.
        static let menuSize: CGFloat = 14.4, menuTracking: CGFloat = 0.61, glyphScale: CGFloat = 1.02

        /// CLA-229 (Jason 21:56 JST 12-12, Designer 2's "1 Tilt" mock), in points of a 308 point
        /// wheel (the Pro Max's), scaled with the wheel. A ring key press tips the wheel toward
        /// its side, with a dark spot there; a turn tips it toward the finger, with a dark dip
        /// under it. A center press presses the button in; the wheel does not tip.
        static let mockWheel: CGFloat = 308, perspective: CGFloat = 900
        /// CLA-249 (Jason 14:00 JST 12-13, Designer 2's values): the tilt grows with the
        /// finger's distance from the middle, k (0 in the middle, 1 at the rim): a press tips
        /// 3.1 k degrees toward the finger, a turn 2.6 k degrees.
        static let pressTilt = 3.1, pressScale: CGFloat = 0.996, turnTilt = 2.6
        /// The finger moves this far before a press becomes a turn.
        static let turnStart: CGFloat = 10
        /// The spots' centers: 42 % of the wheel's width out from its middle (the mock's 8 % in
        /// from the edge). Their fade ends at a share of the distance to the box's far corner,
        /// as CSS's `radial-gradient(circle at ...)` does.
        static let spotOut: CGFloat = 0.42
        /// CLA-249: the press spot sits on the finger, 46 % of the wheel's width times k out
        /// from the middle, its fade ending at 58 %. A turn's fade ends at 44 %.
        static let pressOut: CGFloat = 0.46
        /// The opacity is the lock screen card's black spot (`LockCard.keyLook`); the wheel here takes
        /// its shade from its own color (CLA-444, `WheelShade`).
        static let pressSpot: (opacity: Double, end: CGFloat) = (0.40, 0.58)
        static let turnEnd: CGFloat = 0.44
        /// The pressed center: smaller, darker, with a deeper inner shadow.
        static let centerScale: CGFloat = 0.965
        static let centerDown = [Color(hex: 0x000000), Color(hex: 0x060606)]
        /// Down in 50 ms; the release springs back in 160 ms with a small overshoot (the mock's
        /// cubic-bezier(.3, 1.5, .5, 1)). A turning finger is followed in the same frame
        /// (`turnAnimation`; was a linear 80 ms animation per event).
        static let down = Animation.easeOut(duration: 0.05)
        static let release = Animation.timingCurve(0.3, 1.5, 0.5, 1, duration: 0.16)
        /// The ring's inner lines, 1 point: white 7 % at the top, black 50 % at the bottom.
        static var ringEdge: LinearGradient {
            LinearGradient(
                stops: [
                    .init(color: .white.opacity(0.07), location: 0), .init(color: .clear, location: 0.5),
                    .init(color: .black.opacity(0.5), location: 1),
                ],
                startPoint: .top, endPoint: .bottom)
        }
        /// CLA-467: the White wheel's: black 5 % at the top to 12 % at the bottom.
        static let whiteRingEdge = LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0.12)], startPoint: .top, endPoint: .bottom)
    }
}

/// The iPhone wheel's ring with its thin edge line. CLA-445: in a metal shell it is the Mac's wheel:
/// a light color as the Silver one (pure white is the Mac's own), a dark color as the Black one.
struct FlatRing: View {
    let flat: ClickWheel.Flat
    let size: CGFloat

    var body: some View {
        if flat.flush {
            BLRing(black: !CustomLook.isLight(flat.top), size: size, color: flat.top == 0xffffff ? nil : Color(hex: flat.top))
        } else {
            Circle().fill(LinearGradient(colors: flat.ring, startPoint: .top, endPoint: .bottom))
                .overlay { Circle().strokeBorder(flat.whiteEdge ? ClickWheel.Flat.whiteRingEdge : ClickWheel.Flat.ringEdge, lineWidth: 1) }
                .frame(width: size, height: size)
        }
    }
}

/// CLA-444: the shade of a press or a turn on the ring (CLA-229), a multiply over the wheel and the
/// marks under it (CLA-239): `PressShade`'s color at `center`, nothing at `end` of the way to the
/// box's far corner. The same color fades out, which in a multiply is the fade to white.
struct WheelShade: View {
    /// The wheel's top color.
    let wheel: UInt32
    var turn = false
    let center: UnitPoint, size: CGFloat, strength: Double

    var body: some View {
        let far = hypot(size * max(center.x, 1 - center.x), size * max(center.y, 1 - center.y))
        let part = PressShade.factor(wheel, turn: turn)
        let color = Color(.sRGB, red: part[0], green: part[1], blue: part[2])
        Circle()
            .fill(RadialGradient(colors: [color, color.opacity(0)], center: center, startRadius: 0,
                                 endRadius: (turn ? ClickWheel.Flat.turnEnd : ClickWheel.Flat.pressSpot.end) * far))
            .opacity(strength)
            .frame(width: size, height: size)
            .blendMode(.multiply)  // last: an opacity after it would cut it off from the wheel
            .allowsHitTesting(false)
    }
}

/// The iPhone wheel's center button, at rest or pressed (`down`), with its first-run light.
struct FlatCenter: View {
    let flat: ClickWheel.Flat
    let wheelSize: CGFloat, radius: CGFloat
    let down: Bool
    let glowFrom: Double?
    let centerLight: Bool

    var body: some View {
        // Idea 3: an inner shadow at the top. No outer edge (Jason 17:21 JST 12-12).
        // CLA-229: a press makes it smaller and darker, with a deeper inner shadow. No line around it
        // (Jason 11:10 JST 12-13, as CLA-221).
        let u = wheelSize / ClickWheel.Flat.mockWheel
        return Group {
            if let metal = flat.metal {
                BLCenter(black: metal == .black, radius: radius, down: down)
            } else if flat.whiteCenter {
                WhiteCenter(down: down)
            } else {
                Circle()
                    .fill(LinearGradient(colors: down ? ClickWheel.Flat.centerDown : flat.center, startPoint: .top, endPoint: .bottom)
                        .shadow(.inner(color: .black.opacity(down ? 0.9 : 0.8), radius: down ? 3.5 * u : 2, y: down ? 3 * u : 1)))
            }
        }
            // First run v2 (spec section 3): the light's soft wrap on the button edge.
            .overlay { if let glowFrom, centerLight { CenterWrap(from: glowFrom, radius: radius, hint: flat.hint) } }
            .scaleEffect(down ? ClickWheel.Flat.centerScale : 1)
            .animation(down ? ClickWheel.Flat.down : ClickWheel.Flat.release, value: down)
            .frame(width: radius * 2, height: radius * 2)
            // First run v2: on Hello a cool white light behind the button replaces the blue
            // disc and its border on the iPhone. Same moment as before. Other center glows
            // and the Mac keep `CenterGlow`.
            .background {
                if let glowFrom {
                    if centerLight { CenterLight(from: glowFrom, radius: radius, hint: flat.hint) } else { CenterGlow(from: glowFrom, radius: radius) }
                }
            }
    }
}

/// CLA-467: the White body's center button: flat, with a line of black 9 %, 0.4 points wide, around it.
/// Pressed, its color is 6 % darker, as Silver's (`BL.center`).
struct WhiteCenter: View {
    static let line: CGFloat = 0.4
    let down: Bool

    var body: some View {
        let k = down ? 0.94 : 1
        Circle().fill(Color(.sRGB, red: 248 / 255 * k, green: 249 / 255 * k, blue: 250 / 255 * k))
            .background { Circle().fill(Color.black.opacity(0.09)).padding(-Self.line) }
    }
}
