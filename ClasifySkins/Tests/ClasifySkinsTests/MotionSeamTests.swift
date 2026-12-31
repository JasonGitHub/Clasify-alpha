import AppKit
import SwiftUI
import Testing

@testable import ClasifySkins

extension View {
    /// The views under it draw their moving version, as on a phone with Reduce Motion off. The CI Mac
    /// has the system's Reduce Motion on, so a window test without this sees the still version.
    func motionOn() -> some View { environment(\.reduceMotionOverride, false) }
}

/// The CI Mac has Reduce Motion on (app run 52532555675 printed it 13 times). A view that read only
/// the system's value drew its still version in every window test there, so a motion test could be
/// green and prove nothing. These tests keep the way round it whole:
/// - with no override (the app), a view reads the system's value, as before;
/// - every skin view that reads the system's value also reads the override;
/// - a test file that opens a window says which version it draws, or this suite is red.
@MainActor @Suite(.serialized, .windowTurn) struct MotionSeamTests {
    @MainActor final class Seen { var system: [Bool] = [], view: [Bool] = [] }

    struct Probe: View {
        let seen: Seen
        @Environment(\.accessibilityReduceMotion) private var system
        @ReduceMotion private var reduceMotion
        var body: some View {
            let _ = (seen.system.append(system), seen.view.append(reduceMotion))
            Color.white
        }
    }

    @Test func withNoOverrideAViewReadsTheSystemsValue() async throws {
        #expect(EnvironmentValues().reduceMotionOverride == nil)
        for system in [false, true] {
            #expect(PocketScreen.reduceMotion(system: system, override: nil) == system)
        }
        let app = Seen(), moving = Seen(), still = Seen()
        let window = TestWindow.open(size: CGSize(width: 60, height: 60), VStack {
            Probe(seen: app)
            Probe(seen: moving).motionOn()
            Probe(seen: still).environment(\.reduceMotionOverride, true)
        })
        defer { window.orderOut(nil); window.close() }
        try await BrightnessFadeTests.wait(0.3)
        print("motion seam: system Reduce Motion \(app.system), the app's views read \(app.view), "
            + "under motionOn \(moving.view), under still \(still.view)")
        #expect(!app.view.isEmpty && app.view == app.system)
        #expect(!moving.view.isEmpty && moving.view.allSatisfy { !$0 })
        #expect(!still.view.isEmpty && still.view.allSatisfy { $0 })
    }

    // MARK: - The skins' views

    static let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    static let skins = tests.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Sources/ClasifySkins")

    static func swiftFiles(_ folder: URL) throws -> [String: String] {
        let all = try #require(FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil), "no folder \(folder.path)")
        var files: [String: String] = [:]
        for case let url as URL in all where url.pathExtension == "swift" {
            files[url.lastPathComponent] = try String(contentsOf: url, encoding: .utf8)
        }
        return files
    }

    static func count(_ part: String, in text: String) -> Int { text.components(separatedBy: part).count - 1 }

    /// The files with more reads of the system's value than of the override.
    static func systemOnly(_ files: [String: String]) -> [String] {
        files.filter {
            count(#"@Environment(\.accessibilityReduceMotion)"#, in: $0.value) > count(#"@Environment(\.reduceMotionOverride)"#, in: $0.value)
        }.keys.sorted()
    }

    /// Not yet on the override: the main menu's cover (#1512 adds it with its own check).
    static let notYet: Set<String> = ["MainArt.swift"]

    @Test func everySkinViewReadsTheOverrideToo() throws {
        let files = try Self.swiftFiles(Self.skins)
        #expect(files.count > 50, "the skins' files were not read")
        #expect(Self.systemOnly(files).filter { !Self.notYet.contains($0) } == [])
        // The app never sets it.
        #expect(files.filter { $0.value.contains(#".environment(\.reduceMotionOverride"#) }.keys.sorted() == [])
        // The check can go red.
        #expect(Self.systemOnly(["A.swift": #"@Environment(\.accessibilityReduceMotion) private var reduceMotion"#]) == ["A.swift"])
        #expect(Self.systemOnly(["A.swift": "@ReduceMotion private var reduceMotion"]) == [])
    }

    // MARK: - The window tests

    /// The test files that open a window and draw what the system's setting gives (on the CI Mac: the
    /// still version), each with why that is enough for what it checks. A new motion test does not go
    /// here: it sets `.motionOn()`.
    static let still: [String: String] = [
        "BrightnessFadeTests.swift": "the dim's fade runs with Reduce Motion too; the tests see it part way",
        "CoverEdgeTests.swift": "`shown` reads pictures at rest",
        "FirstRunLightTests.swift": "pictures of the hint labels at full light",
        "HoldMarkTests.swift": "the padlock's blink runs with Reduce Motion too; the test sees it part way",
        "InnerBackgroundGlideTests.swift": "the test sets the place itself",
        "InnerTurnWindowTests.swift": "sizes only",
        "K3DRoomTests.swift": "places of a box only",
        "ListFirstSnapshotTests.swift": "a cover's fade runs with Reduce Motion too; the tests see it part way",
        "NoCoverNoteTests.swift": "the note at rest",
        "PanelBuildTimeTests.swift": "the test sets the turn's place itself; it counts rows",
        "PhoneRetryNoSetupTests.swift": "looks for the setup device only; the rows' arrival is NOT drawn",
        "ReportProblemTests.swift": "window sizes and pictures at rest",
        "ShellLightSnapshotTests.swift": "the shell at rest",
        "TestWindow.swift": "the helper itself",
    ]

    /// The test files that open a window, set no Reduce Motion and are not in `said`.
    static func silent(_ files: [String: String], said: Set<String>) -> [String] {
        files.filter { name, text in
            ["TestWindow.open(", "TestWindow.make(", "NSWindow("].contains { text.contains($0) }
                && ![#".environment(\.reduceMotionOverride"#, ".motionOn()"].contains { text.contains($0) }
                && !said.contains(name)
        }.keys.sorted()
    }

    /// Red: a window test that would draw the still version on the CI Mac and does not say so.
    @Test func aWindowTestSaysWhichVersionItDraws() throws {
        let files = try Self.swiftFiles(Self.tests)
        #expect(files.count > 50, "the test files were not read")
        #expect(Self.silent(files, said: Set(Self.still.keys)) == [],
                "add .motionOn() to the view, or the file to MotionSeamTests.still with the reason")
        // No line for a file that is gone or now sets it.
        #expect(Self.silent(files, said: []) == Self.still.keys.sorted())
        // The check can go red, and `.motionOn()` makes it green.
        let test = "let window = TestWindow.open(size: size, Scene(model: model))"
        #expect(Self.silent(["New.swift": test], said: []) == ["New.swift"])
        #expect(Self.silent(["New.swift": test + ".motionOn()"], said: []) == [])
    }
}
