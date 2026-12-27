import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-408, the rule "only the five parts change" (plan section 5), part 2: the shell, the center
/// button, the wheel, its marks and the border may change; the screen, the album screen, the lock
/// card and Screen On's dark look do not. Each test also shows that its compare can fail.
extension PocketSnapshotTests {
    /// The screens compared. Settings and About name the build in a row (the Body menu), so they
    /// are compared with the same words: one state, and only the parts change (`buildWords`).
    var buildScreens: [(name: String, state: AppState)] {
        [
            ("main", darkModePhone(sel: 1)),
            ("now", darkModePhone([.now])),
            ("cover-flow", darkModePhone([.coverFlow], sel: 2)),
            ("settings", darkModePhone([.settings], sel: 1)),
            ("wheel", darkModePhone([.settings, .settingsGroup(.wheel)])),
            ("about", darkModePhone([.settings, .about])),
        ]
    }

    static let buildWords: Set<String> = ["settings", "about"]
    static let otherBuilds = BodyBuild.allCases.filter { $0 != .invisible }

    @Test(arguments: ["main", "now", "cover-flow", "settings", "wheel", "about"])
    func theScreenIsTheSameOnEveryBuild(screen: String) throws {
        let phone = Self.phones[2], s = try #require(buildScreens.first { $0.name == screen }).state
        let area = BuildArea.screen(buildScreen(phone))
        // The same state with another build's parts, or the whole skin with the build chosen.
        func shot(_ build: BodyBuild, _ system: ColorScheme) throws -> NSBitmapImageRep {
            guard Self.buildWords.contains(screen) else { return try buildShot(with(build, s), phone, system: system) }
            let parts = BuildParts.of(build)
            let view = leaningPhone(with(.invisible, s), phone, parts: parts, flat: .phone(parts: parts), pressed: nil) { _ in ClickWheel.Lean() }
            return try buildPicture(view.environment(\.colorScheme, system), phone)
        }
        var looks: [NSBitmapImageRep] = []
        for (look, system) in [("white", ColorScheme.light), ("dark", .dark)] {
            let invisible = try shot(.invisible, system)
            for build in Self.otherBuilds {
                let other = try shot(build, system)
                try expectEqual(invisible, other, area, "screen-\(screen)-\(look)-\(Self.buildName(build))")
                #expect(try differing(invisible, other) > 10_000, "\(build): the device does not show the build")
            }
            looks.append(invisible)
        }
        // The area is the screen: White and Dark differ in it.
        #expect(try differing(looks[0], looks[1], area) > 10_000, "\(screen): Dark does not show")
    }

    /// The small screens, on the main menu, and Hello after its opening on every phone.
    @Test(arguments: ["se", "16", "pro-max", "duo-outer"])
    func theScreenIsTheSameOnEveryPhone(name: String) throws {
        let phone = try #require(Self.buildPhones.first { $0.name == name })
        let area = BuildArea.screen(buildScreen(phone))
        if name != "pro-max" {  // the six screens have it
            let s = darkModePhone(sel: 1)
            for (look, system) in [("white", ColorScheme.light), ("dark", .dark)] {
                let invisible = try buildShot(with(.invisible, s), phone, system: system)
                for build in Self.otherBuilds {
                    try expectEqual(invisible, buildShot(with(build, s), phone, system: system), area,
                                    "screen-\(name)-main-\(look)-\(Self.buildName(build))")
                }
            }
        }
        try AppState.$firstRunFadeOn.withValue(true) {
            let s = FirstHelloSnapshotTests().hello(), time = try #require(Self.helloTimes.last).time
            let invisible = try buildShot(with(.invisible, s), phone, time: time)
            for build in Self.otherBuilds {
                try expectEqual(invisible, buildShot(with(build, s), phone, time: time), area, "screen-\(name)-hello-\(Self.buildName(build))")
            }
        }
    }

    /// The Duo's inner display and a phone on its side show no device: the album screen is the same.
    @Test(arguments: ["duo", "side"])
    func theAlbumScreenIsTheSameOnEveryBuild(name: String) throws {
        let size = name == "duo" ? InnerAlbumScreenSnapshotTests.duo : InnerAlbumScreenSnapshotTests.side
        let window = Phone(name: name, size: size, safe: EdgeInsets())
        func shot(_ s: AppState) throws -> NSBitmapImageRep {
            #expect(s.innerShows)
            return try buildPicture(PocketSkin(state: s, interactive: false, phone: true), window, time: 1000)
        }
        let strip = InnerHostSnapshotTests.wide(), open = InnerSleeveSnapshotTests.opened()
        for (screen, s) in [("strip", strip), ("open", open)] {
            let today = try shot(with(nil, s))
            for build in BodyBuild.allCases {
                try expectEqual(today, shot(with(build, s)), "album-\(name)-\(screen)-\(Self.buildName(build))")
            }
        }
        #expect(try differing(shot(strip), shot(open)) > 10_000, "\(name): the album does not show")
    }

    /// The lock card and the Always-On screen draw from this content only.
    @Test func theLockCardIsTheSameOnEveryBuild() throws {
        let s = darkModePhone([.now])
        let today = try #require(LockCardContent.now(in: with(nil, s), at: Self.lockAt, cover: nil))
        for build in BodyBuild.allCases {
            #expect(LockCardContent.now(in: with(build, s), at: Self.lockAt, cover: nil) == today, "\(build)")
        }
    }

    /// Screen On's dark look is the screen's: the shell, the border and the wheel stay lit.
    @Test(arguments: ["se", "pro-max", "duo-outer"])
    func theDarkLookStaysOnTheScreen(name: String) throws {
        let phone = try #require(Self.buildPhones.first { $0.name == name })
        var lit = darkModePhone(sel: 1)
        lit.keepScreenOn = true
        var dark = lit
        dark.backlightDark = true
        for build in BodyBuild.allCases {
            let a = try buildShot(with(build, lit), phone), b = try buildShot(with(build, dark), phone)
            try expectEqual(a, b, .around(buildScreen(phone)), "dark-look-\(name)-\(Self.buildName(build))")
            #expect(try differing(a, b, .screen(buildScreen(phone))) > 10_000, "\(build): the screen is not dark")
        }
    }
}
