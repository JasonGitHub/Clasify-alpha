#if os(macOS)  // CLA-202: Mac only
import ClasifyCore
import Foundation

/// CLA-196: the body that the one 3D engine draws. The classic is the K.3D.13 device of the
/// app. Every other body is the same engine with other numbers: the mesh (`K3DMesh(body:)`), the
/// shader (`K3DShader.shader(for:)`) and the textures read them. Units are points, the origin is
/// the body's center, y is up. The textures are 2 px per pt.
public struct K3DBody: Equatable, Sendable {
    /// A rounded rectangle: center and half size, in points.
    struct Box: Equatable, Sendable {
        var x: Double, y: Double, hx: Double, hy: Double, r: Double
    }

    var width: Double, height: Double, depth: Double, radius: Double
    /// The plate's rolled edge: the classic curve (r = 4.4 + 180 (1 - turn / 90°)^9) times this.
    var edgeScale: Double
    /// The steel back's round onto the flat back: in from the side, and down from the straight wall.
    var backIn: Double, backDown: Double
    /// The window: the plate's hole and the glass, then the hole the shader cuts in the plate.
    var window: Box
    var windowCut: SIMD2<Double>
    /// The wheel's and the center button's center.
    var wheelCenter: SIMD2<Double>
    /// The plate's hole for the wheel, the wheel, the button's hole in the wheel, the button.
    var wheelHole: Double, wheel: Double, buttonHole: Double, button: Double
    /// The shader's shade and line radii round the wheel and the button (the mock's numbers).
    var wheelLine: SIMD2<Double>, buttonLine: SIMD2<Double>
    var wheelShade: SIMD2<Double>, wheelBlack: SIMD2<Double>, buttonShade: SIMD2<Double>
    /// The button's dish: its radius in the shader.
    var dish: Double
    /// The wheel's and the button's edges in the front texture, in px from the wheel's center.
    var textureWheel: SIMD2<Double>, textureButton: SIMD2<Double>
    /// The front and back textures: their bundled names, their size in px, and the LCD's rect
    /// in px: x from, x to, y from, y to.
    var front: String, back: String
    var textureSize: SIMD2<Int>
    var lcd: SIMD4<Double>
    /// Ids 250 (bezel) and 251 (LCD) live only above this part of the front texture's height.
    var topPart: Double
    /// The plate's color (the mock's uTint). The wheel and the back do not take it.
    var tint: SIMD3<Double>
    /// The classic has Take apart's parts in its mesh. Other bodies are closed devices only.
    var hasParts: Bool

    /// The classic: the app's device, K.3D.13. These are the numbers the engine had before CLA-196.
    static let classic = K3DBody(
        width: 366, height: 613, depth: 68, radius: 34, edgeScale: 1, backIn: 22, backDown: 24.8,
        window: Box(x: 0, y: 161.25, hx: 156.5, hy: 119.25, r: 7), windowCut: SIMD2(149.5, 112.25),
        wheelCenter: SIMD2(0, -127), wheelHole: 112.65, wheel: 112.8, buttonHole: 41.65, button: 41.8,
        wheelLine: SIMD2(111.6, 112.5), buttonLine: SIMD2(40.6, 41.5), wheelShade: SIMD2(108, 112), wheelBlack: SIMD2(107.5, 111.5),
        buttonShade: SIMD2(46, 42.5), dish: 41, textureWheel: SIMD2(225.8, 224.2), textureButton: SIMD2(82.7, 81.3),
        front: "k3d-front", back: "k3d-back", textureSize: SIMD2(732, 1226), lcd: SIMD4(66, 666, 65, 515), topPart: 0.5,
        tint: SIMD3(0.995, 0.997, 1), hasParts: true)
}

extension K3DBody {
    /// CLA-196, N.3D.1 (frozen 17:11 JST 11-26, design-review/about/nano/n3d1-frozen): the nano.
    /// 388 x 518 x 48, corner 40, the classic's front curve at 3/4, the steel back's round 18 pt
    /// in x 20 pt down. Window (0, 107), half 164.5 x 120, corner 7; wheel (0, -129), r 98;
    /// button r 48. Closed only. Silver: the classic's tint. Not reachable in the app.
    static let nano = K3DBody(
        width: 388, height: 518, depth: 48, radius: 40, edgeScale: 0.75, backIn: 18, backDown: 20,
        window: Box(x: 0, y: 107, hx: 164.5, hy: 120, r: 7), windowCut: SIMD2(157.5, 113),
        wheelCenter: SIMD2(0, -129), wheelHole: 98.65, wheel: 98.8, buttonHole: 48.65, button: 48.8,
        wheelLine: SIMD2(97.6, 98.5), buttonLine: SIMD2(47.6, 48.5), wheelShade: SIMD2(94, 98), wheelBlack: SIMD2(93.5, 97.5),
        buttonShade: SIMD2(53, 49.5), dish: 48, textureWheel: SIMD2(196.8, 195.2), textureButton: SIMD2(97.4, 96),
        front: "k3d-nano-front", back: "k3d-nano-back", textureSize: SIMD2(776, 1036), lcd: SIMD4(88, 688, 80, 528),
        topPart: 0.54, tint: SIMD3(0.995, 0.997, 1), hasParts: false)

    /// The nano's colors (N.3D.2's uTint): Silver and Black keep the classic's tint (Black is
    /// the K.3D.13 Black, `K3DPose.black`); the others color the plate, its edge and the button.
    enum NanoColor: String, CaseIterable, Sendable {
        case silver, black, pink, blue, green, red

        var tint: SIMD3<Double> {
            switch self {
            case .silver, .black: SIMD3(0.995, 0.997, 1)
            case .pink: SIMD3(0.93, 0.36, 0.70)
            case .blue: SIMD3(0.62, 0.86, 0.95)
            case .green: SIMD3(0.62, 0.93, 0.78)
            case .red: SIMD3(0.80, 0.18, 0.32)
            }
        }
    }

    /// The body's size in points, as the 2D device's.
    public var size: CGSize { CGSize(width: width, height: height) }

    /// CLA-196: the body to draw for a state: the Body setting's nano in its color (`body.on`),
    /// else the `nano.try` test switch's, else the classic.
    @MainActor public static func shown(_ state: AppState) -> K3DBody {
        state.shownBody == .nano ? .nano(NanoColor(state.shownColor)) : K3DTry.body
    }

    /// CLA-196: this body in a color: the nano's tint for it; the classic does not change.
    public func colored(_ color: DeviceColor) -> K3DBody { front == K3DBody.nano.front ? .nano(NanoColor(color)) : self }

    /// The nano in a color: its tint. Draw `.black` with `K3DPose.black`.
    static func nano(_ color: NanoColor) -> K3DBody {
        var body = nano
        body.tint = color.tint
        return body
    }
}

/// CLA-196 (Jason 21:39 JST 12-02, "flags for me to try them"): the test switch for the nano,
/// UserDefaults `nano.try`: silver, black, pink, blue, green or red. Off when it is not set or
/// has any other value. myPod never writes it. With it on, the 2D device (`NanoBody`) and every
/// 3D draw of the device (turns, About, the arrival, spins) are the nano in that color, closed
/// only. Read once, at the first 3D draw, so a change needs a new launch.
enum K3DTry {
    static let key = "nano.try"

    /// The nano's color for a value of the switch, or nil (off).
    static func color(_ value: String?) -> K3DBody.NanoColor? {
        value.flatMap { K3DBody.NanoColor(rawValue: $0) }
    }

    static let nano = color(UserDefaults.standard.string(forKey: key))

    /// The body the renderer draws.
    static var body: K3DBody { nano.map { K3DBody.nano($0) } ?? .classic }

    /// The 3D body's black: with the nano on, its color decides; else the device's color.
    static func black(_ device: Bool) -> Bool { nano.map { $0 == .black } ?? device }

    /// The device's size in points (`PocketSkin.size`): the drawn body's.
    static var size: CGSize { CGSize(width: body.width, height: body.height) }

    /// The body's LCD in points from the device's top left (the texture is 2 px per pt).
    static func lcd(_ b: K3DBody) -> CGRect {
        CGRect(x: b.lcd.x / 2, y: b.lcd.z / 2, width: (b.lcd.y - b.lcd.x) / 2, height: (b.lcd.w - b.lcd.z) / 2)
    }

    /// The nano's wheel labels: where `ClickWheel` centers each label in the wheel's box
    /// (`wheel(_:)`), so its ink sits on the 3D model's label (measured on k3d-nano-front.png:
    /// MENU (99, 15.75), play (98.25, 180.75), prev (21.75, 98.75), next (176.25, 98.75)). The
    /// labels are the classic's, at the same size. A label's ink is up to 0.75 pt off its center.
    static let nanoLabels: [ClickWheel.Zone: CGPoint] = [
        .menu: CGPoint(x: 99.5, y: 15), .play: CGPoint(x: 98.5, y: 180.5),
        .prev: CGPoint(x: 21.5, y: 98.75), .next: CGPoint(x: 176, y: 98.75),
    ]

    /// The body's wheel, as `ClickWheel` takes it: its box in points from the device's top left,
    /// and the center button's radius. The classic's are the 2D wheel's: 225 at (70.5, 321), 40.8.
    static func wheel(_ b: K3DBody) -> (box: CGRect, button: CGFloat) {
        let size = 2 * b.wheel - 0.6
        let x = b.width / 2 + b.wheelCenter.x, y = b.height / 2 - b.wheelCenter.y
        return (CGRect(x: x - size / 2, y: y - size / 2, width: size, height: size), b.button - 1)
    }
}
#endif
