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

    @Test func theBodyTakesTheWheelsPlace() {
        for build in BodyBuild.allCases {
            var s = state(on: true)
            s.bodyBuild = build
            #expect(row(s, "Body") == build.rawValue && row(s, "Wheel") == nil)
            #expect(PhoneAbout.rows(s).map(\.0) == ["Songs", "Albums", "Playlists", "Version", "Service", "Body", "Model"])
        }
        let off = state(on: false)
        #expect(row(off, "Wheel") == "Red" && row(off, "Body") == nil)
    }

    @Test func foundersHaveNoBodyRow() {
        AppState.$founderEditionOn.withValue(true) {
            let s = state(on: true)
            #expect(s.founderEdition && row(s, "Body") == nil && row(s, "Wheel") == nil)
        }
    }
}
