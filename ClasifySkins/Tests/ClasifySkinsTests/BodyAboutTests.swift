import ClasifyCore
import Testing

@testable import ClasifySkins

/// CLA-408: the iPhone's About names the body ("Body", "Silver Black") where it named the wheel's
/// color. With the switch off it is today's row. Founders have neither, as before.
@Suite struct BodyAboutTests {
    func state(on: Bool) -> AppState {
        var s = AppState(platform: .phone)
        s.bodyBuildOff = !on
        s.wheelColor = .red
        return s
    }

    func row(_ s: AppState, _ label: String) -> String? {
        PhoneAbout.rows(s).first { $0.0 == label }?.1
    }


}
