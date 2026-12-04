import AppKit
import ClasifyCore
import ClasifySkins
import QuartzCore
import SwiftUI

/// CLA-196 (the window frame test, Jason OK 01:17 JST 12-04): with the test flag `frametest.on`
/// (UserDefaults, read only, off by default; on the pre-1.0 removal list) the app opens on
/// Settings with the Body row selected and switches Body 5 times (ending on the Nano), then turns
/// the color on the Color row, with the input the Return key and the wheel send: on the Nano,
/// then back on the Classic (Jason OK 13:14 JST 12-04: color turns on both bodies). Each body gets
/// a single pick, a second pick after 90° (a follow-up spin runs) and a second pick in the spin's
/// first frames (before 2°).
/// It writes one line for each 3D frame and each room or window change to stdout, with the time
/// on the same clock as a screen capture's frames (`CACurrentMediaTime`). It writes no file: the
/// CI script reads stdout and captures the window itself (`scripts/frame-test`).
/// With the flag off, none of this runs.
@MainActor enum FrameTest {
    static let on = UserDefaults.standard.bool(forKey: "frametest.on")
    /// The skin's input (`K3DSpikeSkin.input`), set when the skin shows.
    static var input: ((Action) -> Void)?
    /// When the first switch comes, after the launch; then the time between switches.
    static let firstSwitch = 5.0, between = 3.0, bodySwitches = 5
    /// Color turns: the time between them, and when the second pick comes: after 90° of the
    /// Settings spin (0.15 s fade, then 90° at 0.25 s of its 0.5 s turn), or before its turn starts.
    static let colorBetween = 1.4, pairBetween = 1.8, afterMiddle = 0.5, beforeTurn = 0.12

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
            var n = 0
            @MainActor func next(_ kind: String) {
                n += 1
                log("switch \(n) \(kind)")
            }
            for _ in 1...bodySwitches {
                next("body")
                input(.select)
                try? await Task.sleep(for: .seconds(between))
            }
            // The Nano now; then one more Body switch, to the Classic.
            for last in [false, true] {
                if last { lowerWindow() }
                input(.wheel(1))  // the Color row, under Body
                try? await Task.sleep(for: .seconds(0.5))
                do {  // one single pick: the run ends 8 s or more before the 45 s capture does
                    next("color")
                    input(.select)
                    try? await Task.sleep(for: .seconds(colorBetween))
                }
                for (kind, second) in [("chain", afterMiddle), ("double", beforeTurn)] {
                    next(kind)
                    input(.select)
                    try? await Task.sleep(for: .seconds(second))
                    input(.select)
                    try? await Task.sleep(for: .seconds(pairBetween))
                }
                if last { break }
                input(.wheel(-1))  // the Body row
                try? await Task.sleep(for: .seconds(0.5))
                next("body")
                input(.select)
                try? await Task.sleep(for: .seconds(between))
            }
            log("done")
        }
    }

    /// The Classic's window on the runner's 768 pt screen sits at the screen's top, with 3 pt of
    /// room above it for a spin (`K3DRoom.fit`). That case is not what the Classic color turns
    /// check (CTO 12-04: a separate fault). The window goes down 40 pt, so it has about 43 pt of
    /// room above, more than the Classic grows near 90° (about 16 pt); its device stays on screen.
    private static func lowerWindow() {
        guard let window = NSApp.windows.first(where: { !($0 is NSPanel) && $0.level == .normal && $0.isVisible }) else {
            return log("error no window to lower")
        }
        var frame = window.frame
        frame.origin.y -= 40
        window.setFrame(frame, display: true)
        log("lowerWindow window=\(text(window.frame))")
    }

    /// One line on stdout, only with the flag on.
    static func log(_ line: @autoclosure () -> String) {
        guard on else { return }
        let text = "FRAMETEST t=\(String(format: "%.4f", CACurrentMediaTime())) \(line())\n"
        FileHandle.standardOutput.write(Data(text.utf8))
    }

    /// A date on the log's clock (`CACurrentMediaTime`).
    static func media(_ date: Date) -> String { String(format: "%.4f", CACurrentMediaTime() + date.timeIntervalSinceNow) }

    static func text(_ r: EdgeInsets) -> String { "\(f(r.top)),\(f(r.leading)),\(f(r.bottom)),\(f(r.trailing))" }
    static func text(_ s: CGSize) -> String { "\(f(s.width))x\(f(s.height))" }
    static func text(_ r: NSRect) -> String { "\(f(r.minX)),\(f(r.minY)),\(f(r.width))x\(f(r.height))" }
    private static func f(_ v: CGFloat) -> String { String(format: "%.1f", Double(v)) }
}
