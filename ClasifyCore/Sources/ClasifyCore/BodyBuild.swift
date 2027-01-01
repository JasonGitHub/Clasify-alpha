/// The iPhone's body builds (CLA-408, Jason "lets build it" 23:23 JST 12-26, Designer 2's
/// body-build-spec.md): the device's shell, center button, wheel, marks and screen border as one
/// set of parts (`BuildParts` in the skins). Nothing on the screen changes. Invisible is today's
/// device with the Black wheel. Not the Mac's `DeviceBody`.
public enum BodyBuild: String, CaseIterable, Sendable {
    case invisible = "Invisible", invisibleRed = "Invisible Red"
    /// CLA-467 (Jason 18:40 JST 01-01): Invisible's twin in white.
    case white = "White"
    case graphite = "Graphite"
    case silver = "Silver", silverBlack = "Silver Black"
    /// The person's own: `AppState.custom`.
    case custom = "Custom"

    /// The name that the person sees. CLA-445: Graphite is now the Mac's black body, named Black; its
    /// raw value is the saved one and stays, so a phone that saved Graphite opens on Black.
    public var title: String { self == .graphite ? "Black" : rawValue }
}

/// CLA-408: the shell of a custom build. The center button, the screen border and the shell's
/// light go with it, as in the finished builds.
public enum BodyShell: String, CaseIterable, Sendable {
    /// CLA-467 (Jason 18:48 JST 01-01): White is flat, with the wheel drawn by Invisible's rules.
    case invisible = "Invisible", white = "White", graphite = "Graphite", silver = "Silver"

    /// The name that the person sees (`BodyBuild.title`).
    public var title: String { self == .graphite ? "Black" : rawValue }

    /// Black and Silver: they have the Mac's wheel, in one color with no edge line.
    public var isMetal: Bool { self == .graphite || self == .silver }

    public var next: BodyShell {
        switch self {
        case .invisible: .white
        case .white: .graphite
        case .graphite: .silver
        case .silver: .invisible
        }
    }
}

/// CLA-408: a color as the wheel moves it: hue 0 ..< 360, strength and brightness 0 ... 100. Not a
/// code, because black would forget its hue and strength.
public struct BodyColor: Equatable, Sendable {
    public var hue: Double, strength: Double, brightness: Double

    public init(hue: Double, strength: Double, brightness: Double) {
        (self.hue, self.strength, self.brightness) = (hue, strength, brightness)
    }
}

/// The three bars of the color screen, top to bottom (`AppState.bodyColorBar`).
public enum BodyColorBar: Int, CaseIterable, Sendable { case color, strength, brightness }

/// What the color screen changes: the wheel, or the wheel's text and icons.
public enum BodyColorPart: Equatable, Sendable { case wheel, text }

/// CLA-408: the person's own build. It stays when they try another build and come back.
public struct CustomBody: Equatable, Sendable {
    public var shell = BodyShell.invisible
    public var wheel = BodyColor.start
    /// Nil is Auto: the text color follows the wheel's (`CustomLook.autoText`).
    public var text: BodyColor?

    public init(shell: BodyShell = .invisible, wheel: BodyColor = .start, text: BodyColor? = nil) {
        (self.shell, self.wheel, self.text) = (shell, wheel, text)
    }

    /// The color that the color screen shows and turns.
    public func color(_ part: BodyColorPart) -> BodyColor { part == .wheel ? wheel : shownText }

    mutating func turn(_ part: BodyColorPart, _ bar: BodyColorBar, by steps: Int) {
        let turned = color(part).turned(bar, by: steps)
        if part == .wheel { wheel = turned } else { text = turned }
    }
}

extension AppState {
    /// The build that the device draws: Invisible while `Features.bodyBuild` is off, and on the Mac.
    public var shownBuild: BodyBuild { features.bodyBuild ? bodyBuild : .invisible }

    /// The person can change the shell from here (Settings, Body, Custom, a color screen), so both
    /// metal shells wait drawn and a change shows at once. False while the switch is off.
    public var choosesBody: Bool {
        guard features.bodyBuild else { return false }
        return switch top.screen {
        case .settings, .bodies, .customBody, .bodyColor: true
        default: false
        }
    }

    /// The color screen's active bar. The Wheel Color screen has the row of ready colors above its
    /// bars (CLA-448): nil while the row is active.
    public var bodyColorBar: BodyColorBar? {
        top.screen == .bodyColor(.wheel) ? BodyColorBar(rawValue: top.sel - 1) : BodyColorBar(rawValue: top.sel) ?? .color
    }

    /// CLA-448: the row of ready colors on the Wheel Color screen. The tenth is "Custom" (CLA-449): the
    /// shell's own wheel color until the person mixes one, then the last mixed color until the screen closes.
    public var readyRow: ReadyRow {
        let place = top.onCustomWheel ? nil : custom.readyPlace, colors = CustomLook.readyWheels
        return ReadyRow(name: place.map { colors[$0].name } ?? BodyBuild.custom.title,
                        codes: colors.map { $0.code(on: custom.shell) } + [(place == nil ? custom.wheel : customWheel).code],
                        chosen: place ?? colors.count, active: bodyColorBar == nil)
    }

    /// The color that the row's Custom puts on the wheel.
    private var customWheel: BodyColor { top.customWheel ?? BodyColor(code: CustomLook.shellWheel(custom.shell)) }

    /// A wheel step on the color screen: the next ready color, one a step, or the active bar. At the
    /// row's ends nothing moves, so nothing clicks (`wheelMoved`).
    mutating func turnBodyColor(_ part: BodyColorPart, by steps: Int) {
        if part == .wheel && readyRow.isCustom { (top.customWheel, top.onCustomWheel) = (custom.wheel, true) }
        if let bar = bodyColorBar { return custom.turn(part, bar, by: steps) }
        let row = readyRow, place = min(max(row.chosen + steps, 0), row.codes.count - 1)
        guard place != row.chosen else { return }
        top.onCustomWheel = place == CustomLook.readyWheels.count
        if top.onCustomWheel { custom.wheel = customWheel } else { custom.pickReady(place) }
    }
}

/// What the row of ready colors shows (CLA-448).
public struct ReadyRow: Equatable, Sendable {
    /// The chosen color's name.
    public var name: String
    /// The nine ready ones and Custom's.
    public var codes: [UInt32], chosen: Int
    var isCustom: Bool { chosen == CustomLook.readyWheels.count }
    /// The wheel moves the row, not a bar.
    public var active: Bool

    public init(name: String, codes: [UInt32], chosen: Int, active: Bool) {
        (self.name, self.codes, self.chosen, self.active) = (name, codes, chosen, active)
    }
}
