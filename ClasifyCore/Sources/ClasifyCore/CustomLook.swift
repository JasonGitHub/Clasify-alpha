import Foundation

/// CLA-408: the color rules of the Custom build (Designer 2's body-build-spec.md, "Custom"; the
/// same formulas as the approved mock). Plain numbers only: the skins draw the result.
extension BodyColor {
    /// Today's Deep Blue: Custom starts with it.
    public static let start = BodyColor(code: 0x363b4f)

    /// The color of a 0xRRGGBB code. A grey has hue 0. `code` gives the same code back.
    public init(code: UInt32) {
        let (red, green, blue) = code.channels
        let (r, g, b) = (red / 255, green / 255, blue / 255)
        let top = max(r, g, b), spread = top - min(r, g, b)
        let sixth = if spread == 0 { 0.0 } else if top == r { (g - b) / spread + 6 }
            else if top == g { (b - r) / spread + 2 } else { (r - g) / spread + 4 }
        self.init(
            hue: (sixth * 60).truncatingRemainder(dividingBy: 360),
            strength: top == 0 ? 0 : spread / top * 100, brightness: top * 100)
    }

    /// 0xRRGGBB, each part rounded half up. Any number gives a color: strength and brightness count
    /// as 0 to 100, and a value that is not finite counts as 0 (`UInt32` stops the app on those).
    public var code: UInt32 {
        func share(_ value: Double) -> Double { value.isFinite ? min(100, max(0, value)) / 100 : 0 }
        let sixth = hue.isFinite ? hue / 60 : 0, strength = share(strength), brightness = share(brightness)
        func part(_ n: Double) -> Double {
            let k = (n + sixth).truncatingRemainder(dividingBy: 6)
            return 255 * brightness * (1 - strength * max(0, min(k, 4 - k, 1)))
        }
        return UInt32(red: part(5), green: part(3), blue: part(1))
    }

    /// The color after the wheel moved `steps` on one bar. Color goes 7.5 degrees per step and
    /// wraps around. On a grey, white or black wheel that would show nothing, so it also lifts a
    /// low strength to 60 and a low brightness to 50. The other two bars go 4 % per step, on whole
    /// 4 % places, and stop at 0 and 100.
    public func turned(_ bar: BodyColorBar, by steps: Int) -> BodyColor {
        guard steps != 0 else { return self }
        func moved(_ value: Double) -> Double {
            min(100, max(0, ((value + Double(steps) * 4) / 4).rounded() * 4))
        }
        var next = self
        switch bar {
        case .color:
            next.hue = (hue + Double(steps % 48) * 7.5 + 360).truncatingRemainder(dividingBy: 360)
            if strength < 15 { next.strength = 60 }
            if brightness < 20 { next.brightness = 50 }
        case .strength: next.strength = moved(strength)
        case .brightness: next.brightness = moved(brightness)
        }
        return next
    }
}

/// What the wheel shows, as 0xRRGGBB. `flush`: one flat color with no edge line, as on Black and Silver.
public struct WheelLook: Equatable, Sendable {
    public var top: UInt32, bottom: UInt32, marks: UInt32, flush: Bool
    public init(top: UInt32, bottom: UInt32, marks: UInt32, flush: Bool) {
        (self.top, self.bottom, self.marks, self.flush) = (top, bottom, marks, flush)
    }
}

public enum CustomLook {
    /// A wheel color of the old Settings > Wheel > Color row, as it was drawn.
    public struct OldWheel: Equatable, Sendable {
        public let color: WheelColor, top: UInt32, bottom: UInt32, marks: UInt32
    }
    /// All seven, in the old row's order. A person who has one of them sees it unchanged (Jason
    /// 23:29 JST 12-26), so it keeps its own bottom color and marks, not the rules below.
    public static let oldWheels = WheelColor.allCases.map { color in
        let (top, bottom, marks): (UInt32, UInt32, UInt32) = switch color {
        case .black: (0x242424, 0x181818, 0x999999)
        case .silver: (0xbabec1, 0xaeb2b4, 0x3a4047)
        case .red: (0x7c1211, 0x6d0609, 0xcdb8b6)
        case .burgundy: (0x521a23, 0x48161f, 0xb99aa0)
        case .midnight: (0x252d34, 0x21272e, 0x9aa3ad)
        case .deepBlue: (0x363b4f, 0x2e3345, 0xa3a9bb)
        case .cosmicOrange: (0xa75a26, 0x98501f, 0xf6ece4)
        }
        return OldWheel(color: color, top: top, bottom: bottom, marks: marks)
    }

    static func old(_ code: UInt32) -> OldWheel? { oldWheels.first { $0.top == code } }

    /// 0 for black, 1 for white.
    public static func luminance(_ code: UInt32) -> Double {
        let (r, g, b) = code.channels
        return 0.2126 * pow(r / 255, 2.2) + 0.7152 * pow(g / 255, 2.2) + 0.0722 * pow(b / 255, 2.2)
    }

    /// A light wheel has dark marks, and in a metal shell the drawing of the Mac's Silver wheel.
    public static func isLight(_ code: UInt32) -> Bool { luminance(code) > 0.2 }

    /// Wheel Text "Auto": an old wheel color keeps its own marks; any other color gets dark marks
    /// when it is light (luminance above 0.2), else light ones. CLA-445: a pure white wheel in a
    /// `metal` shell is the Mac's silver one, so it gets the Mac's marks.
    public static func autoText(on code: UInt32, metal: Bool = false) -> UInt32 {
        if metal && code == 0xffffff { return 0x8d939a }
        if let old = old(code) { return old.marks }
        return isLight(code) ? code.mixed(to: 0, by: 0.74) : code.mixed(to: 255, by: 0.78)
    }
}

extension CustomBody {
    /// The device of a person who has an old wheel color: today's body with that color.
    public init(old color: WheelColor) {
        let top = CustomLook.oldWheels.first { $0.color == color }?.top
        self.init(wheel: top.map(BodyColor.init(code:)) ?? .start)
    }

    /// The wheel's color, on Invisible with its darker bottom, and the marks.
    public var look: WheelLook {
        let top = wheel.code, flush = shell != .invisible
        let bottom = flush ? top : CustomLook.old(top)?.bottom ?? top.mixed(to: 0, by: 0.14)
        return WheelLook(top: top, bottom: bottom, marks: text?.code ?? CustomLook.autoText(on: top, metal: flush), flush: flush)
    }

    /// The person's text color, or the one that Auto shows. Wheel Text > Custom starts from it.
    public var shownText: BodyColor { text ?? BodyColor(code: CustomLook.autoText(on: wheel.code, metal: shell != .invisible)) }
}

extension UInt32 {
    /// Red, green and blue of a 0xRRGGBB code, 0 to 255.
    fileprivate var channels: (Double, Double, Double) {
        (Double(self >> 16 & 0xff), Double(self >> 8 & 0xff), Double(self & 0xff))
    }

    /// Each part is rounded half up.
    fileprivate init(red: Double, green: Double, blue: Double) {
        func whole(_ part: Double) -> UInt32 { UInt32(part.rounded()) }
        self = whole(red) << 16 | whole(green) << 8 | whole(blue)
    }

    /// The code moved toward a grey (0 black, 255 white) by a share of 0 to 1.
    fileprivate func mixed(to grey: Double, by share: Double) -> UInt32 {
        let (r, g, b) = channels
        return UInt32(red: r + (grey - r) * share, green: g + (grey - g) * share, blue: b + (grey - b) * share)
    }
}
