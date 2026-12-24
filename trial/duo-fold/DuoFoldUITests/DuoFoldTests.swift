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
        let d = XCUIDevice.shared
        let steps: [(String, () -> Void)] = [
            ("open-180", { hinge.angle = .pi }),
            ("A-tall-from-wideL", { d.orientation = .landscapeLeft }),
            ("A-swipe-one-cover", { Self.swipe(app, down: true) }),
            ("wideL-1", { d.orientation = .portrait }),
            ("B-tall-from-wideL", { d.orientation = .landscapeRight }),
            ("wideR-1", { d.orientation = .portraitUpsideDown }),
            ("C-tall-from-wideR", { d.orientation = .landscapeLeft }),
            ("wideR-2", { d.orientation = .portraitUpsideDown }),
            ("D-tall-from-wideR", { d.orientation = .landscapeRight }),
            ("wideR-3", { d.orientation = .portraitUpsideDown }),
            ("wideL-end", { d.orientation = .portrait }),
            ("closed-end", { hinge.angle = 0 }),
        ]
        for (name, act) in steps {
            print("duo act: \(name) at \(Int(Date().timeIntervalSince1970))")
            act()
            sleep(8)
            report(name, app)
        }
    }

    /// One slow drag along the tall window's long side, about one cover: on a picture turned with
    /// its top at the window's left edge, a move down the window is a move left on the album
    /// screen (`InnerTurn.contentVector`), which brings the next cover to the middle.
    private static func swipe(_ app: XCUIApplication, down: Bool) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: down ? 0.68 : 0.32))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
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
