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
        let app = XCUIApplication(bundleIdentifier: env["DUO_APP_ID"] ?? "com.cappyai.mypod")
        app.activate()
        sleep(UInt32(env["DUO_BOOT_WAIT"] ?? "") ?? 60)
        report("start", app)
        guard let hinge = XCUIDevice.shared.hinge else {
            print("duo step: none: XCUIDevice.shared.hinge is nil")
            return
        }
        let steps: [(String, () -> Void)] = [
            ("open-128", { hinge.angle = 128 * .pi / 180 }),
            ("open-180", { hinge.angle = .pi }),
            ("turn-left", { XCUIDevice.shared.orientation = .landscapeLeft }),
            ("turn-right", { XCUIDevice.shared.orientation = .landscapeRight }),
            ("turn-back", { XCUIDevice.shared.orientation = .portrait }),
            ("closed", { hinge.angle = 0 }),
        ]
        for (name, act) in steps {
            act()
            sleep(8)
            report(name, app)
        }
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
