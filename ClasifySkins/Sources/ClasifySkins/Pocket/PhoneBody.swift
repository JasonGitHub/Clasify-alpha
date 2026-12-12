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
    /// The wheel: 252 points on a 393 point phone, at most 78 % of the space under the screen.
    static let wheelWidth: CGFloat = 252, wheelPhone: CGFloat = 393, wheelShare: CGFloat = 0.78
    /// The wheel's center at 49.5 % of the space between the screen and the safe area's bottom.
    /// On a phone with a Home button (no bottom safe area), the space ends 16 points above the
    /// phone's bottom.
    static let wheelCenter: CGFloat = 0.495, spaceEndHomeButton: CGFloat = 16
    /// The center button: 39.6 % of the wheel.
    static let buttonShare: CGFloat = 0.396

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
        let side = min(Self.wheelWidth * size.width / Self.wheelPhone, Self.wheelShare * space)
        let center = screen.maxY + Self.wheelCenter * space
        wheel = CGRect(x: (size.width - side) / 2, y: center - side / 2, width: side, height: side)
    }
}

/// CLA-202: the iPhone body that `PocketSkin` draws (`PocketBodyPart.phone`): black, filling the
/// phone, with the screen and the wheel at `PhoneLook`'s places.
struct PhoneBody<Screen: View, Wheel: View>: View {
    let screenHeight: CGFloat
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
            let look = PhoneLook(size: geo.size, safe: safeArea ?? safe, screenHeight: screenHeight)
            ZStack(alignment: .topLeading) {
                Color.black
                screen()
                    // The screens ask for covers by the pixels they take after this scale.
                    .transformEnvironment(\.pocketMeasures) { $0.pointsPerUnit = look.scale }
                    .frame(width: Pocket.screenWidth, height: screenHeight, alignment: .topLeading)
                    .scaleEffect(look.scale, anchor: .topLeading)
                    .frame(width: look.screen.width, height: look.screen.height, alignment: .topLeading)
                    .offset(x: look.screen.minX, y: look.screen.minY)
                wheel(look.wheel.width, look.wheel.width * PhoneLook.buttonShare / 2)
                    .offset(x: look.wheel.minX, y: look.wheel.minY)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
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
