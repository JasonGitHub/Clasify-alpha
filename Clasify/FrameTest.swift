import AppKit
import ClasifyCore
import ClasifySkins
import QuartzCore
import SwiftUI

/// CLA-196 (the window frame test, Jason OK 01:17 JST 12-04): with the test flag `frametest.on`
/// (UserDefaults, read only, off by default; on the pre-1.0 removal list) the app opens on
/// Settings with the Body row selected and switches Body 5 times (ending on the Nano), then turns
/// the Nano's color 3 times on the Color row, with the input the Return key and the wheel send.
/// It writes one line for each 3D frame and each room or window change to stdout, with the time
/// on the same clock as a screen capture's frames (`CACurrentMediaTime`). It writes no file: the
/// CI script reads stdout and captures the window itself (`scripts/frame-test`).
/// With the flag off, none of this runs.
@MainActor enum FrameTest {
    static let on = UserDefaults.standard.bool(forKey: "frametest.on")
    /// The skin's input (`K3DSpikeSkin.input`), set when the skin shows.
    static var input: ((Action) -> Void)?
    /// When the first switch comes, after the launch; then the time between switches.
    static let firstSwitch = 6.0, between = 3.0, bodySwitches = 5, colorTurns = 3

    /// Settings, with the Body row selected, over the main menu.
    static func state() -> AppState {
        var s = AppState()
        s.settings = ClasifyCore.Settings(from: UserDefaults.standard)
        s.stack = [Frame(screen: .main), Frame(screen: .settings)]
        s.top.sel = s.rows(for: s.top).firstIndex(of: .body) ?? 0
        return s
    }

    /// Starts the log and the switches.
    static func start() {
        K3DFrameLog.sink = { log($0) }
        // Reduce Motion or no Metal makes a Body switch plain (no spin): the log says which.
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        log("start body.on=\(UserDefaults.standard.string(forKey: "body.on") ?? "-") reduceMotion=\(reduce) canDraw=\(K3DFlip.canDraw)")
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(firstSwitch))
            guard let input else { return log("error no input") }
            for n in 1...bodySwitches {
                log("switch \(n) body")
                input(.select)
                try? await Task.sleep(for: .seconds(between))
            }
            input(.wheel(1))  // the Color row, under Body
            try? await Task.sleep(for: .seconds(1))
            for n in 1...colorTurns {
                log("switch \(bodySwitches + n) color")
                input(.select)
                try? await Task.sleep(for: .seconds(between))
            }
            log("done")
        }
    }

    /// One line on stdout, only with the flag on.
    static func log(_ line: @autoclosure () -> String) {
        guard on else { return }
        let text = "FRAMETEST t=\(String(format: "%.4f", CACurrentMediaTime())) \(line())\n"
        FileHandle.standardOutput.write(Data(text.utf8))
    }

    static func text(_ r: EdgeInsets) -> String { "\(f(r.top)),\(f(r.leading)),\(f(r.bottom)),\(f(r.trailing))" }
    static func text(_ s: CGSize) -> String { "\(f(s.width))x\(f(s.height))" }
    static func text(_ r: NSRect) -> String { "\(f(r.minX)),\(f(r.minY)),\(f(r.width))x\(f(r.height))" }
    private static func f(_ v: CGFloat) -> String { String(format: "%.1f", Double(v)) }
}
