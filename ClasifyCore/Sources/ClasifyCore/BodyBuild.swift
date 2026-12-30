/// The iPhone's body builds (CLA-408, Jason "lets build it" 23:23 JST 12-26, Designer 2's
/// body-build-spec.md): the device's shell, center button, wheel, marks and screen border as one
/// set of parts (`BuildParts` in the skins). Nothing on the screen changes. Invisible is today's
/// device with the Black wheel. Not the Mac's `DeviceBody`.
public enum BodyBuild: String, CaseIterable, Sendable {
    case invisible = "Invisible", invisibleRed = "Invisible Red", graphite = "Graphite"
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
    case invisible = "Invisible", graphite = "Graphite", silver = "Silver"

    /// The name that the person sees (`BodyBuild.title`).
    public var title: String { self == .graphite ? "Black" : rawValue }

    public var next: BodyShell {
        switch self {
        case .invisible: .graphite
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

/// The three bars of the color screen, top to bottom. The active one is the frame's `sel`.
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

    /// The color screen's active bar.
    public var bodyColorBar: BodyColorBar { BodyColorBar(rawValue: top.sel) ?? .color }
}
