/// CLA-408: a custom build's colors. Stand-ins until the real rules come (Body menu plan, M2): the
/// names stay, the values change.
extension BodyColor {
    /// #363b4f, the wheel of a person who never picked one.
    public static let start = BodyColor(code: 0x363b4f)

    /// 0xRRGGBB. Stand-in: any color is a grey of its green value.
    public init(code: UInt32) {
        self.init(hue: 0, strength: 0, brightness: Double((code >> 8) & 0xff) / 2.55)
    }

    /// 0xRRGGBB. Stand-in: the grey of `brightness`.
    public var code: UInt32 { UInt32((min(max(brightness, 0), 100) * 2.55).rounded()) * 0x010101 }

    /// One bar moved by `steps` of the wheel. Stand-in: no ends, no wrap.
    public func turned(_ bar: BodyColorBar, by steps: Int) -> BodyColor {
        var color = self
        switch bar {
        case .color: color.hue += Double(steps) * 7.5
        case .strength: color.strength += Double(steps) * 4
        case .brightness: color.brightness += Double(steps) * 4
        }
        return color
    }
}

/// What the wheel shows. `flush`: one flat color with no edge line, on Graphite and Silver.
public struct WheelLook: Equatable, Sendable {
    public var top: UInt32, bottom: UInt32, marks: UInt32, flush: Bool

    public init(top: UInt32, bottom: UInt32, marks: UInt32, flush: Bool) {
        (self.top, self.bottom, self.marks, self.flush) = (top, bottom, marks, flush)
    }
}

extension CustomBody {
    public var look: WheelLook {
        WheelLook(top: wheel.code, bottom: wheel.code, marks: shownText.code, flush: shell != .invisible)
    }

    /// `text`, or Auto's color. Stand-in: one light grey.
    public var shownText: BodyColor { text ?? BodyColor(code: 0x999999) }
}

/// Stand-ins, so that the saving part builds: M2 writes the table of the old wheel colors.
public enum CustomLook {
    public struct OldWheel: Equatable, Sendable { public let color: WheelColor, top: UInt32, bottom: UInt32, marks: UInt32 }

    public static let oldWheels: [OldWheel] = []
    public static func luminance(_ code: UInt32) -> Double { 0 }
    public static func autoText(on code: UInt32) -> UInt32 { 0x999999 }
}

extension CustomBody {
    /// The look of a wheel color from before the builds: Invisible, that color, Auto.
    public init(old: WheelColor) { self.init() }
}
