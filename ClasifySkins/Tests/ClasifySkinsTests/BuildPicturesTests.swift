import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-408: the pictures for Designer 2's check of the builds (plan section 6), real size at 3x,
/// with made-up songs and flat covers: `build-<phone>-<build>-<what>.png` in `SNAPSHOT_DIR`.
extension PocketSnapshotTests {
    static let metalBuilds = [BodyBuild.graphite, .silver]

    func saveBuildPicture(_ state: AppState, _ phone: Phone, _ build: BodyBuild, _ what: String, system: ColorScheme = .light,
                          pressed: ClickWheel.Zone? = nil, time: Double = 1) throws {
        let shot = try buildShot(with(build, state), phone, system: system, pressed: pressed, time: time, scale: 3)
        try checkAndSave(shot, phone, build, what)
    }

    func checkAndSave(_ shot: NSBitmapImageRep, _ phone: Phone, _ build: BodyBuild, _ what: String) throws {
        #expect(shot.pixelsWide == Int(phone.size.width) * 3 && shot.pixelsHigh == Int(phone.size.height) * 3)
        try saveBuild(shot, "\(phone.name)-\(Self.buildName(build))-\(what)")
    }

    @Test(arguments: [BodyBuild.invisible, .invisibleRed, .graphite, .silver, .silverBlack])
    func proMaxPicturesOfEachBuild(build: BodyBuild) throws {
        for (screen, s) in buildScreens where ["main", "settings", "wheel", "about"].contains(screen) {
            try saveBuildPicture(s, Self.phones[2], build, screen)
        }
    }

    @Test func metalPicturesWithADarkScreen() throws {
        for build in Self.metalBuilds {
            try saveBuildPicture(darkModePhone(sel: 1), Self.phones[2], build, "main-dark", system: .dark)
        }
    }

    /// The center hint's light on Hello, at the bottom and at the top of its breath.
    @Test func metalPicturesOfTheCenterHint() throws {
        try AppState.$firstRunFadeOn.withValue(true) {
            let s = FirstHelloSnapshotTests().hello(), phone = Self.phones[2]
            let from = s.helloAt + FirstHello.opening + FirstHello.glowAt + FirstRunLight.period
            for build in Self.metalBuilds {
                try saveBuildPicture(s, phone, build, "hint-weakest", time: from)
                try saveBuildPicture(s, phone, build, "hint-strongest", time: from + FirstRunLight.breathIn)
            }
        }
    }

    @Test func metalPicturesOfThePresses() throws {
        let phone = Self.phones[2], s = darkModePhone(sel: 1)
        for build in Self.metalBuilds {
            let parts = BuildParts.of(build)
            let menu = leaningPhone(with(build, s), phone, parts: parts, flat: .phone(parts: parts), pressed: .menu, hold: true) { self.leanPress(.menu, $0) }
            try checkAndSave(buildPicture(menu, phone, scale: 3), phone, build, "press-menu")
            try saveBuildPicture(s, phone, build, "press-center", pressed: .center)
        }
    }

    @Test(arguments: ["se", "duo-outer"])
    func metalPicturesOnTheSmallScreens(name: String) throws {
        let phone = try #require(Self.buildPhones.first { $0.name == name }), s = darkModePhone(sel: 1)
        for build in Self.metalBuilds {
            try saveBuildPicture(s, phone, build, "main-white")
            try saveBuildPicture(s, phone, build, "main-dark", system: .dark)
        }
    }
}
