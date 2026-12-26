import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-408: the parts of the five builds, as the spec's table, and the shared piece's rule:
/// Invisible is today's device, pixel for pixel.
extension PocketSnapshotTests {
    @Test func eachBuildHasTheSpecsParts() {
        let parts = Dictionary(uniqueKeysWithValues: BodyBuild.allCases.map { ($0, BuildParts.of($0)) })
        #expect(parts[.invisible] == BuildParts.invisible)
        #expect(ClickWheel.Flat.phone(parts: .invisible) == ClickWheel.Flat.phone, "Invisible is today's Black wheel")
        #expect(BodyBuild.allCases.map { parts[$0]!.shell } == [.black, .black, .graphite, .silver, .silver])
        #expect(BodyBuild.allCases.map { parts[$0]!.center } == [.built, .built, .graphite, .silver, .silver])
        #expect(BodyBuild.allCases.map { parts[$0]!.wheel.top } == [0x242424, 0xa11d1a, 0x131313, 0xffffff, 0x131313])
        #expect(BodyBuild.allCases.map { parts[$0]!.wheel.bottom } == [0x181818, 0x820d0e, 0x131313, 0xffffff, 0x131313])
        #expect(BodyBuild.allCases.map { parts[$0]!.wheel.flush } == [false, false, true, true, true])
        #expect(BodyBuild.allCases.map { parts[$0]!.marks } == [0x999999, 0xf3e4e2, 0xb7b7b7, 0x626262, 0xb7b7b7])
        #expect(BodyBuild.allCases.map { parts[$0]!.border } == [.built, .built, .black, .black, .black])
    }

    @Test func invisibleIsTodaysPhonePixelForPixel() throws {
        for phone in Self.phones {
            var s = phoneLibrary()
            let today = try renderDark(s, phone, "build-check-today", artwork: .none).bitmap
            s.bodyBuildTest = true
            let on = try renderDark(s, phone, "build-check-invisible", artwork: .none).bitmap
            #expect(on.representation(using: .png, properties: [:]) == today.representation(using: .png, properties: [:]), "\(phone.name)")
        }
    }
}
