// Trial (do not merge, Jason's OK 19:29 JST 12-24): can a script open and turn the iPhone Duo
// simulator? The Apple route, `XCUIDevice.shared.hinge` (Xcode 27.3) and
// `XCUIDevice.shared.orientation`. The workflow launched myPod in hand mode (`-FakeMusic`) with
// its stdout kept; this test only attaches to it (`activate`), so the play log stays in that file.
// Each step prints one "duo step:" line and writes a marker file the workflow waits for, so the
// workflow takes its `simctl io` pictures after each step.
import XCTest
#if canImport(XCUIAutomation)
import XCUIAutomation
#endif

final class DuoFoldTests: XCTestCase {
    private var env: [String: String] { ProcessInfo.processInfo.environment }

    func testOpenAndTurn() throws {
        continueAfterFailure = true  // run 3: a busy app must not end the steps
        let app = XCUIApplication(bundleIdentifier: env["DUO_APP_ID"] ?? "com.cappyai.mypod")
        app.activate()
        sleep(UInt32(env["DUO_BOOT_WAIT"] ?? "") ?? 60)
        report("closed-start", app)
        guard let hinge = XCUIDevice.shared.hinge else {
            print("duo step: none: XCUIDevice.shared.hinge is nil")
            return
        }
        // Check run 2 (CTO 23:27 JST 12-24): all four cases, from each wide way to each tall way.
        // On the open inner display: device portrait = wide window (scene landscapeLeft), device
        // upside down = wide window (scene landscapeRight), device landscapeLeft = tall window
        // (scene portrait), device landscapeRight = tall window (scene upside down). The app's
        // play log says the scene way at each step ("scene geometry: ...").
        // Check run 3 (CTO 00:00 JST 12-25): a swipe pair in the wide window first (control),
        // then in case A (tall portrait, picture top at the window's left edge): a move down the
        // window is a move left on the album screen. Then a tap on a side cover.
        let d = XCUIDevice.shared
        let steps: [(String, () -> Void)] = [
            ("open-180", { hinge.angle = .pi }),
            ("W-swipe-left", { Self.drag(app, from: (0.5, 0.5), to: (0.3, 0.5)) }),
            ("W-swipe-right", { Self.drag(app, from: (0.5, 0.5), to: (0.7, 0.5)) }),
            ("A-tall-from-wideL", { d.orientation = .landscapeLeft }),
            ("A-swipe-down", { Self.drag(app, from: (0.5, 0.5), to: (0.5, 0.7)) }),
            ("A-swipe-up", { Self.drag(app, from: (0.5, 0.5), to: (0.5, 0.3)) }),
            // The album screen's point (0.75 of its width, middle height) in the tall window.
            ("A-tap-side-cover", { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap() }),
            ("wideL-back", { d.orientation = .portrait }),
            ("closed-end", { hinge.angle = 0 }),
        ]
        for (name, act) in steps {
            print("duo act: \(name) at \(Int(Date().timeIntervalSince1970))")
            act()
            sleep(8)
            report(name, app)
        }
    }

    /// One drag at normal speed between two points of the window (fractions of its size).
    private static func drag(_ app: XCUIApplication, from: (Double, Double), to: (Double, Double)) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: from.0, dy: from.1))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: to.0, dy: to.1))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    private func report(_ name: String, _ app: XCUIApplication) {
        let window = app.windows.firstMatch
        let frame = window.exists ? window.frame : .zero
        let angle = XCUIDevice.shared.hinge.map { String(format: "%.3f", $0.angle) } ?? "nil"
        print("duo step: \(name) at \(Int(Date().timeIntervalSince1970)): hinge \(angle) rad, "
              + "window \(Int(frame.width)) x \(Int(frame.height)) pt, orientation \(XCUIDevice.shared.orientation.rawValue), "
              + "screens \(XCUIScreen.screens.count), app state \(app.state.rawValue)")
        // Run 1: a picture of the display that is off fails the test ("Cannot screenshot inactive
        // display"), so only the lit one (`XCUIScreen.main`).
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "\(name)-lit"
        shot.lifetime = .keepAlways
        add(shot)
        // The workflow's picture loop waits for this file (the test runner sees the Mac's /tmp).
        if let dir = env["DUO_MARK_DIR"] {
            try? Data().write(to: URL(fileURLWithPath: dir).appendingPathComponent("step-\(name)"))
            sleep(4)  // time for the workflow's pictures before the next step
        }
    }
}
