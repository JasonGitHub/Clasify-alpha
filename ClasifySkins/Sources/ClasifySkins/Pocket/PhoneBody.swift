import ClasifyCore
import SwiftUI

/// CLA-202 (E5): the iPhone body. The phone is all black; the one set of screens and a flat
/// wheel sit on it. The screen is drawn in units, 300 wide, and scaled to the phone. All the
/// places come from the phone's size and safe area, so every iPhone gets the same look.
public struct PhoneLook: Equatable, Sendable {
    /// The screen's width as a part of the phone's width.
    static let screenShare: CGFloat = 0.889
    /// The screen's top under the safe area's top: 31 points, 14 on a phone with a Home button.
    static let screenGap: CGFloat = 31, screenGapHomeButton: CGFloat = 14
    /// "Classic feel" (Jason 19:30 JST 12-12): the wheel is 70 % of the phone's width, at most
    /// 78 % of the space under the screen (440 point phone: 308 points).
    static let wheelShareOfWidth: CGFloat = 0.70, wheelShare: CGFloat = 0.78
    /// The wheel's top: 54/125 of the space the wheel leaves, plus 20 points on a 440 point
    /// phone, in scale with the phone's width (Pro Max: 85 under the screen, 65 above the
    /// space's end), never past the space's end. On a phone with a Home button (no bottom
    /// safe area), the space ends 16 points above the phone's bottom.
    static let wheelTop: CGFloat = 54.0 / 125.0, wheelDrop: CGFloat = 20, wheelPhone: CGFloat = 440
    static let spaceEndHomeButton: CGFloat = 16
    /// The center button: 35.7 % of the wheel.
    static let buttonShare: CGFloat = 0.357

    /// The screen's frame on the phone, in points, and its scale from units.
    public let screen: CGRect
    public let scale: CGFloat
    /// The wheel's frame on the phone, in points.
    public let wheel: CGRect

    /// `size` is the whole phone screen; `safe` its safe area. A phone with no bottom safe area
    /// has a Home button (iPhone SE).
    public init(size: CGSize, safe: EdgeInsets, screenHeight: CGFloat) {
        let homeButton = safe.bottom == 0
        let width = size.width * Self.screenShare
        scale = width / Pocket.screenWidth
        let top = safe.top + (homeButton ? Self.screenGapHomeButton : Self.screenGap)
        screen = CGRect(x: (size.width - width) / 2, y: top, width: width, height: screenHeight * scale)
        let space = size.height - (homeButton ? Self.spaceEndHomeButton : safe.bottom) - screen.maxY
        let side = min(Self.wheelShareOfWidth * size.width, Self.wheelShare * space)
        // On a very short phone the drop would pass the space's end: the wheel stops there.
        let center = min(screen.maxY + (space - side) * Self.wheelTop + side / 2 + Self.wheelDrop * size.width / Self.wheelPhone,
                         screen.maxY + space - side / 2)
        wheel = CGRect(x: (size.width - side) / 2, y: center - side / 2, width: side, height: side)
    }

    private init(screen: CGRect, scale: CGFloat, wheel: CGRect) {
        (self.screen, self.scale, self.wheel) = (screen, scale, wheel)
    }

    /// iPhone Duo outer display (Jason's BUILD OK 01:00 JST 12-23; spec
    /// design-review/iphone-cx/duo/outer-43-build/spec.md; Designer 2's MATCH numbers 12-23). All
    /// its numbers are here. On the 466 x 678 point display: the screen ring's outer edge from x
    /// 65.67 to 400.33 (the camera's left edge) and from y 41.67, so the lit 4:3 screen is x 68.67
    /// to 397.33, y 44.67 to 291.17. The wheel is 251 points, 65 points under the ring, centered.
    enum Outer43 {
        /// The ring's outer edge: this far from each side (the camera on the right) and from the top.
        static let ringSide: CGFloat = 65.67, ringTop: CGFloat = 41.67
        /// The ring outside the lit screen: `PhoneBezel`'s 2 point rim and its 1 point line. A
        /// number, not `PhoneBezel.rimWidth + 1`: a view's statics are main actor (a test checks it).
        static let ring: CGFloat = 3
        /// The wheel: 251 / 466 of the width, 65 points under the ring.
        static let wheelShare: CGFloat = 251.0 / 466.0, wheelGap: CGFloat = 65
    }

    /// The Duo's outer display (`PhoneScreen.short`): the 4:3 screen and the wheel at the spec's
    /// places. Another short size keeps the same ring margins and gap, and the wheel shrinks to
    /// fit above the safe area's bottom, so the layout stays centered and inside the display.
    public static func outer43(size: CGSize, safe: EdgeInsets, screenHeight: CGFloat = 225) -> PhoneLook {
        let o = Outer43.self
        let width = max(size.width - 2 * (o.ringSide + o.ring), 0)
        let scale = width / Pocket.screenWidth
        let screen = CGRect(x: o.ringSide + o.ring, y: o.ringTop + o.ring, width: width, height: screenHeight * scale)
        let top = screen.maxY + o.ring + o.wheelGap
        let side = max(min(o.wheelShare * size.width, size.height - safe.bottom - top), 0)
        let wheel = CGRect(x: (size.width - side) / 2, y: top, width: side, height: side)
        return PhoneLook(screen: screen, scale: scale, wheel: wheel)
    }
}

/// CLA-202: the iPhone body that `PocketSkin` draws (`PocketBodyPart.phone`): black, filling the
/// phone, with the screen and the wheel at `PhoneLook`'s places.
struct PhoneBody<Screen: View, Wheel: View>: View {
    let screenHeight: CGFloat
    /// The Duo's outer display: the 4:3 screen at `PhoneLook.outer43`'s places.
    var short = false
    /// For picture tests, which have no safe area: the phone's own.
    @Environment(\.phoneSafeArea) private var safeArea
    /// The screen at its unit size, and the wheel at the size it is given.
    @ViewBuilder let screen: () -> Screen
    @ViewBuilder let wheel: (_ side: CGFloat, _ button: CGFloat) -> Wheel

    var body: some View {
        // The outer reader keeps the safe area, so it gives the real insets (status area, Home
        // indicator). A reader that ignores the safe area can get zero insets, which
        // would put the screen under the camera cutout. The inner reader fills the whole phone.
        GeometryReader { outer in
            full(safe: outer.safeAreaInsets)
        }
    }

    private func full(safe: EdgeInsets) -> some View {
        GeometryReader { geo in
            let look = short ? PhoneLook.outer43(size: geo.size, safe: safeArea ?? safe, screenHeight: screenHeight)
                : PhoneLook(size: geo.size, safe: safeArea ?? safe, screenHeight: screenHeight)
            ZStack(alignment: .topLeading) {
                Color.black
                PhoneBezel(screen: look.screen)
                    .modifier(OpeningPart(part: .screen))  // first run: the opening draws the device
                screen()
                    // The screens ask for covers by the pixels they take after this scale.
                    .transformEnvironment(\.pocketMeasures) { $0.pointsPerUnit = look.scale }
                    .frame(width: Pocket.screenWidth, height: screenHeight, alignment: .topLeading)
                    .scaleEffect(look.scale, anchor: .topLeading)
                    .frame(width: look.screen.width, height: look.screen.height, alignment: .topLeading)
                    .overlay { PhoneBezel.GlassShadow() }
                    .clipShape(RoundedRectangle(cornerRadius: PhoneBezel.glassRadius))
                    // The opening fades the screen on with one black over it, not with `.opacity`:
                    // SwiftUI fades each layer on its own, so the light glass under Hello showed
                    // through a faded Hello (no blink, CTO 12-19).
                    .overlay { OpeningDark().clipShape(RoundedRectangle(cornerRadius: PhoneBezel.glassRadius)) }
                    .offset(x: look.screen.minX, y: look.screen.minY)
                wheel(look.wheel.width, look.wheel.width * PhoneLook.buttonShare / 2)
                    .modifier(OpeningPart(part: .wheel))
                    .offset(x: look.wheel.minX, y: look.wheel.minY)
                OpeningLine(look: look, size: geo.size)
            }
            .transformEnvironment(\.firstRunOpening) { opening in
                let lengths = Opening.lengths(look)
                opening?.circle = lengths.circle / lengths.total
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
    }
}

/// Idea 2 (Jason 15:36 JST 12-12, Designer 2's values, in phone points): a 2 point #2a2a2a
/// frame around the screen, outside its rect, so the screen keeps its place and size. A 1
/// point #0e0e0e line runs outside the frame, and a 1 point white 7 % line shows under it.
struct PhoneBezel: View {
    let screen: CGRect
    static let rimWidth: CGFloat = 2, outerRadius: CGFloat = 8, glassRadius: CGFloat = 6

    var body: some View {
        let rim = screen.insetBy(dx: -Self.rimWidth, dy: -Self.rimWidth), line = rim.insetBy(dx: -1, dy: -1)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: Self.outerRadius + 1).fill(Color.white.opacity(0.07))
                .frame(width: line.width, height: line.height).offset(x: line.minX, y: line.minY + 1)
            RoundedRectangle(cornerRadius: Self.outerRadius + 1).fill(Color(hex: 0x0e0e0e))
                .frame(width: line.width, height: line.height).offset(x: line.minX, y: line.minY)
            RoundedRectangle(cornerRadius: Self.outerRadius).fill(Color(hex: 0x2a2a2a))
                .frame(width: rim.width, height: rim.height).offset(x: rim.minX, y: rim.minY)
        }
        .allowsHitTesting(false)
    }

    /// The glass's inner shadow at the top: black 35 %, blur 2, 1 point down. It is the
    /// shade of everything outside the glass, moved down and blurred, seen through the glass.
    struct GlassShadow: View {
        var body: some View {
            GeometryReader { geo in
                Path { path in
                    path.addRect(CGRect(origin: .zero, size: geo.size).insetBy(dx: -12, dy: -12))
                    path.addRoundedRect(in: CGRect(origin: .zero, size: geo.size),
                                        cornerSize: CGSize(width: PhoneBezel.glassRadius, height: PhoneBezel.glassRadius))
                }
                .fill(Color.black.opacity(0.35), style: FillStyle(eoFill: true))
                .offset(y: 1)
                .blur(radius: 2)
            }
            .allowsHitTesting(false)
        }
    }
}

private struct PhoneSafeAreaKey: EnvironmentKey {
    static let defaultValue: EdgeInsets? = nil
}

extension EnvironmentValues {
    /// CLA-202: a phone's safe area for a picture test, which draws with none. Nil: the real one.
    var phoneSafeArea: EdgeInsets? {
        get { self[PhoneSafeAreaKey.self] }
        set { self[PhoneSafeAreaKey.self] = newValue }
    }
}
