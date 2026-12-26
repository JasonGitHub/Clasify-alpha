import Testing
@testable import ClasifyCore

/// CLA-408 (Jason "lets build it" 23:23 JST 12-26, Designer 2's body-build-spec.md): the iPhone's
/// builds behind `Features.bodyBuild`, off for everyone. No Settings row and no saved value yet.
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

    /// The rows and the saved values are today's with the switch on too, the wheel's color included.
    @Test func theRowsAndTheSavedValuesStay() {
        let today = state(.phone, on: false)
        var s = state(.phone, on: true)
        (s.bodyBuild, s.wheelColor) = (.graphite, .red)
        for screen in [Screen.settings, .settingsGroup(.wheel)] {
            #expect(s.rows(for: Frame(screen: screen)) == today.rows(for: Frame(screen: screen)))
        }
        let store = FakeSettings(), before = FakeSettings()
        s.settings.save(to: store)
        s.bodyBuild = .invisible
        s.settings.save(to: before)
        #expect(store.values == before.values && store.values["settings.wheelColor"] == "Red")
    }
}
