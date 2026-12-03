import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-196 (Jason 12-03): with `body.on`, the device draws the Body setting's body in its color.
/// The nano is the same picture as with the `nano.try` test switch (build 552), and with the
/// flag off the classic draws as before. PNGs: the main menu and Hello on each nano color.
@Suite @MainActor struct BodySkinTests {
    /// The device at 2x, with the state as given and the test switch as given.
    func shot(_ state: AppState, nanoTry: K3DBody.NanoColor? = nil) throws -> CGImage {
        let skin = PocketSkin(state: state, interactive: false)
            .environment(\.animationTime, 0).environment(\.nanoTry, nanoTry)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = 2
        return try #require(renderer.cgImage)
    }

    func bytes(_ image: CGImage) -> [UInt8] { K3DNanoMatchTests.bgra(image) }

    /// The main menu, with the flag, body and color as given.
    func menu(flag: Bool, body: DeviceBody, color: DeviceColor) -> AppState {
        var s = AppState.silver
        s.stack = [Frame(screen: .main)]
        s.bodyOn = flag; s.body = body; s.nanoColor = color
        return s
    }

    @Test func theNanoSettingDrawsTheNanoAsTheTestSwitchDoes() throws {
        for color in [DeviceColor.silver, .pink, .black] {
            let nano = K3DBody.NanoColor(color), b = K3DBody.nano(nano)
            let setting = try shot(menu(flag: true, body: .nano, color: color))
            #expect(setting.width == Int(b.width) * 2 && setting.height == Int(b.height) * 2, "\(color)")
            let test = try shot(menu(flag: false, body: .classic, color: color), nanoTry: nano)
            #expect(bytes(setting) == bytes(test), "\(color): the same picture as nano.try")
            K3DNanoMatchTests().save(bytes(setting), setting.width, setting.height, "body-nano-\(nano)-menu")
        }
    }

    @Test func offOrOnTheClassicTheClassicDrawsAsBefore() throws {
        let before = try shot(.silver)
        for (flag, body) in [(false, DeviceBody.nano), (true, .classic)] {
            let image = try shot(menu(flag: flag, body: body, color: .pink))
            var old = AppState.silver
            old.stack = [Frame(screen: .main)]
            #expect(bytes(image) == bytes(try shot(old)), "flag \(flag), \(body)")
        }
        #expect(before.width == Int(PocketSkin.classicSize.width) * 2)
    }

    /// The screen fills the drawn body's LCD: 224 on the nano, so About's 205 pt view and its
    /// thumb are as in 552.
    @Test func eachBodysScreenIsItsLCDsHeight() throws {
        #expect(K3DTry.lcd(K3DBody.nano(.silver)).height == 224 && Pocket.screenHeight == 225)
        var about = AppState.silver
        about.stack = [Frame(screen: .main), Frame(screen: .about)]
        about.bodyOn = true; about.body = .nano; about.nanoColor = .green
        let setting = try shot(about)
        about.bodyOn = false
        let test = try shot(about, nanoTry: .green)
        #expect(bytes(setting) == bytes(test))
        K3DNanoMatchTests().save(bytes(setting), setting.width, setting.height, "body-nano-green-about")
    }

    @Test func theSmallDeviceIsTheBodys() throws {
        func preview(_ device: DeviceBody, nanoTry: K3DBody.NanoColor? = nil) throws -> [UInt8] {
            let view = SetupPreview(color: .pink, device: device, screen: .hello, cable: .on).frame(width: 150, height: 225)
                .environment(\.nanoTry, nanoTry)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            return bytes(try #require(renderer.cgImage))
        }
        #expect(try preview(.nano) == preview(.classic, nanoTry: .pink))
        #expect(try preview(.nano) != preview(.classic))
        #expect(SetupPreview.state(.pink, .nano).shownColor == .pink && SetupPreview.state(.silver).deviceColor == .silver)
    }
}
