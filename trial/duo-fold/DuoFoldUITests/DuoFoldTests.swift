// Trial (do not merge): can a script fold and open the iPhone Duo simulator? The Apple route,
// `XCUIDevice.shared.hinge` (Xcode 27.3). It drives the installed SIM_WALK myPod build by its
// bundle ID (the fake library, no account), so the app and its project stay unchanged.
// Each pose prints one "duo pose:" line with the time, the hinge angle and the window size,
// and attaches one screenshot per screen. The workflow reads the lit display meanwhile.
import XCTest
#if canImport(XCUIAutomation)
import XCUIAutomation
#endif

final class DuoFoldTests: XCTestCase {
    private var env: [String: String] { ProcessInfo.processInfo.environment }

    func testFoldPoses() throws {
        let app = XCUIApplication(bundleIdentifier: env["DUO_APP_ID"] ?? "com.cappyai.mypod")
        app.launchArguments = ["-SimWalk"]
        app.launch()
        // Apple (Xcode 27.2 notes): screenshots may be black for a few minutes after boot.
        sleep(UInt32(env["DUO_BOOT_WAIT"] ?? "") ?? 150)
        guard let hinge = XCUIDevice.shared.hinge else {
            print("duo pose: none: XCUIDevice.shared.hinge is nil")
            XCTFail("no hinge")
            return
        }
        report("start", app)
        let poses: [(String, CGFloat)] = [("closed", 0), ("half", 130 * .pi / 180), ("open", .pi)]
        for (name, angle) in poses {
            hinge.angle = angle
            sleep(10)
            report(name, app)
        }
        // Held wide: the open device turned (research: may report success and not turn).
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(10)
        report("open-wide", app)
        XCUIDevice.shared.orientation = .portrait
        sleep(5)
        hinge.angle = 0
        sleep(10)
        report("closed-again", app)
    }

    private func report(_ name: String, _ app: XCUIApplication) {
        let window = app.windows.firstMatch
        let frame = window.exists ? window.frame : .zero
        let angle = XCUIDevice.shared.hinge.map { "\($0.angle)" } ?? "nil"
        print("duo pose: \(name) at \(Date().timeIntervalSince1970): hinge \(angle) rad, "
              + "window \(frame.width) x \(frame.height) pt, orientation \(XCUIDevice.shared.orientation.rawValue), "
              + "screens \(XCUIScreen.screens.count), app state \(app.state.rawValue)")
        for (i, screen) in XCUIScreen.screens.enumerated() {
            let shot = XCTAttachment(screenshot: screen.screenshot())
            shot.name = "\(name)-screen\(i)"
            shot.lifetime = .keepAlways
            add(shot)
        }
    }
}
