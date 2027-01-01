import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-408: the parts of the five builds, as the spec's table, and the shared piece's rule:
/// Invisible is today's device, pixel for pixel.
extension PocketSnapshotTests {
    @Test func eachBuildHasTheSpecsParts() {
        let builds = BodyBuild.allCases.filter { $0 != .custom }
        let parts = Dictionary(uniqueKeysWithValues: builds.map { ($0, BuildParts.of($0)) })
        #expect(parts[.invisible] == BuildParts.invisible)
        #expect(ClickWheel.Flat.phone(parts: .invisible) == ClickWheel.Flat.phone, "Invisible is today's Black wheel")
        #expect(builds.map { parts[$0]!.shell } == [.black, .black, .white, .graphite, .silver, .silver])
        #expect(builds.map { parts[$0]!.center } == [.built, .built, .white, .graphite, .silver, .silver])
        #expect(builds.map { parts[$0]!.wheel.top } == [0x242424, 0xa11d1a, 0xe2e6e8, 0x202123, 0xffffff, 0x202123])
        #expect(builds.map { parts[$0]!.wheel.bottom } == [0x181818, 0x820d0e, 0xd9dee2, 0x202123, 0xffffff, 0x202123])
        #expect(builds.map { parts[$0]!.wheel.flush } == [false, false, false, true, true, true])
        #expect(builds.map { parts[$0]!.wheel.whiteEdge } == [false, false, true, false, false, false])
        #expect(builds.map { parts[$0]!.marks } == [0x999999, 0xf3e4e2, 0xffffff, 0xededed, 0x8d939a, 0xededed])
        #expect(builds.map { parts[$0]!.border } == [.built, .built, .built, .black, .black, .black])
    }

    /// Custom is its shell's finished build with its own wheel and marks; the other parts never differ.
    @Test func aCustomBuildTakesItsShellsParts() {
        for (shell, build) in [(BodyShell.invisible, BodyBuild.invisible), (.white, .white), (.graphite, .graphite), (.silver, .silver)] {
            let custom = CustomBody(shell: shell, wheel: BodyColor(code: 0x808080), text: BodyColor(code: 0x202020))
            var parts = BuildParts.of(.custom, custom: custom)
            let look = custom.look, own = BuildParts.of(build)
            #expect(parts.wheel == BuildParts.Wheel(top: look.top, bottom: look.bottom, flush: shell.isMetal, whiteEdge: shell == .white) && parts.marks == look.marks)
            (parts.wheel, parts.marks) = (own.wheel, own.marks)
            #expect(parts == own, "\(shell)")
        }
    }

    @Test func theBodyRowsSayTheBuildAndShowTheColors() {
        var s = phoneLibrary()
        (s.bodyBuild, s.custom.shell) = (.silverBlack, .graphite)
        func text(_ row: Row) -> Labels.RowText { Labels.row(row, on: .settings, in: s) }
        #expect(text(.bodies) == .init(label: "Body", value: "Silver Black", opens: true))
        #expect(BodyBuild.allCases.map { text(.build($0)).opens } == [false, false, false, false, false, false, true])
        #expect(text(.customShell) == .init(label: "Shell", value: "Black"))
        #expect(text(.customWheel) == .init(label: "Wheel Color", opens: true, swatch: s.custom.wheel.code))
        #expect(text(.customTextMode) == .init(label: "Wheel Text", value: "Auto"))
        s.custom.text = BodyColor(code: 0x202020)
        #expect(text(.customTextMode).value == "Custom" && text(.customText).swatch == s.custom.shownText.code)
        let titles = [Screen.bodies, .customBody, .bodyColor(.wheel), .bodyColor(.text)].map { Labels.title($0, in: s) }
        #expect(titles == ["Body", "Custom", "Wheel Color", "Text Color"])
    }

    @Test func invisibleIsTodaysPhonePixelForPixel() throws {
        for phone in Self.phones {
            var s = phoneLibrary()
            s.bodyBuildOff = true
            let today = try renderDark(s, phone, "build-check-today", artwork: .none).bitmap
            s.bodyBuildOff = false
            let on = try renderDark(s, phone, "build-check-invisible", artwork: .none).bitmap
            #expect(on.representation(using: .png, properties: [:]) == today.representation(using: .png, properties: [:]), "\(phone.name)")
        }
    }
}
