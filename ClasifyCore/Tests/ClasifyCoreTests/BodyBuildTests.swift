import Testing
@testable import ClasifyCore

/// CLA-408 (Jason "lets build it" 23:23 JST 12-26, Designer 2's body-build-spec.md): the iPhone's
/// builds behind `Features.bodyBuild`, off for everyone. The Settings
/// row and its screens: `BodyMenuTests`. What is saved: `BodySavedTests`.
@Suite struct BodyBuildTests {
    func state(_ platform: Platform, on: Bool) -> AppState {
        var s = mainMenu()
        s.platform = platform
        s.bodyBuildTest = on
        return s
    }

    @Test func offForEveryoneTheDeviceIsInvisible() {
        for platform in [Platform.phone, .mac, .macStore] {
            #expect(!Features(platform).bodyBuild)
            var s = state(platform, on: false)
            s.bodyBuild = .silver
            #expect(s.shownBuild == .invisible)
        }
    }

    @Test func theTestSwitchShowsTheBuildOnThePhoneOnly() {
        for build in BodyBuild.allCases {
            var s = state(.phone, on: true)
            #expect(s.shownBuild == .invisible)  // the start
            s.bodyBuild = build
            #expect(s.shownBuild == build)
            send(&s, .reset)
            #expect(s.shownBuild == build)
            for platform in [Platform.mac, .macStore] {
                var mac = state(platform, on: true)
                mac.bodyBuild = build
                #expect(mac.shownBuild == .invisible && !mac.features.bodyBuild)
            }
        }
    }
}
