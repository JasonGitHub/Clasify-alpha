import ClasifyCore

/// CLA-408: the parts of one iPhone device, as a real one is made: shell, center button, wheel,
/// marks and screen border. The drawing code reads one part each and never asks for the build's
/// name, so a new build is one more set of parts. The values are Designer 2's body-build-spec.md,
/// and CLA-445's mac-bodies/spec.md for the metal ones: the Mac's black and silver bodies.
struct BuildParts: Equatable, Sendable {
    /// `black` is the built body and `white` its twin, both one flat color (CLA-467); the metal ones
    /// have the spec's light.
    enum Shell: Sendable { case black, white, graphite, silver }
    /// The same material as the shell; `graphite` is the Mac's black. `built` is today's button.
    /// `white` is flat, with a fine line around it.
    enum Center: Sendable { case built, white, graphite, silver }
    /// The ring's colors, top to bottom. `flush`: the Mac's wheel in the color `top`. `whiteEdge`:
    /// the edge line of the White wheel.
    struct Wheel: Equatable, Sendable {
        var top: UInt32, bottom: UInt32, flush = false, whiteEdge = false
    }
    /// `built` is today's thin frame; `black` is 5 points of pure black outside the screen.
    enum Border: Sendable { case built, black }

    var shell = Shell.black
    var center = Center.built
    var wheel = Wheel(top: 0x242424, bottom: 0x181818)
    /// The color of MENU and the wheel's icons.
    var marks: UInt32 = 0x999999
    var border = Border.built

    /// Today's device with the Black wheel.
    static let invisible = BuildParts()

    /// `custom` is the person's own build: the shell's parts, with its own wheel and marks.
    static func of(_ build: BodyBuild, custom: CustomBody = CustomBody()) -> BuildParts {
        let blackWheel = Wheel(top: 0x202123, bottom: 0x202123, flush: true)
        let whiteWheel = Wheel(top: 0xffffff, bottom: 0xffffff, flush: true)
        return switch build {
        case .invisible: .invisible
        case .invisibleRed: BuildParts(wheel: Wheel(top: 0xa11d1a, bottom: 0x820d0e), marks: 0xf3e4e2)
        case .white: BuildParts(shell: .white, center: .white, wheel: Wheel(top: 0xe2e6e8, bottom: 0xd9dee2, whiteEdge: true), marks: 0xffffff)
        case .graphite: BuildParts(shell: .graphite, center: .graphite, wheel: blackWheel, marks: BL.label(black: true), border: .black)
        case .silver: BuildParts(shell: .silver, center: .silver, wheel: whiteWheel, marks: BL.label(black: false), border: .black)
        case .silverBlack: BuildParts(shell: .silver, center: .silver, wheel: blackWheel, marks: BL.label(black: true), border: .black)
        case .custom: of(custom)
        }
    }

    private static func of(_ custom: CustomBody) -> BuildParts {
        var parts: BuildParts = switch custom.shell {
        case .invisible: .invisible
        case .white: of(BodyBuild.white)
        case .graphite: of(BodyBuild.graphite)
        case .silver: of(BodyBuild.silver)
        }
        let look = custom.look
        parts.wheel = Wheel(top: look.top, bottom: look.bottom, flush: look.flush, whiteEdge: parts.wheel.whiteEdge)
        parts.marks = look.marks
        return parts
    }
}
