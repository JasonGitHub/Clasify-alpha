import AppKit
import QuartzCore
import SwiftUI
import Testing

/// Real windows for the tests that read what Core Animation shows (set #1263, 0415c42: the
/// brightness fade's window showed its start value for the whole 2 s fade, then the end value).
/// The window suites run at the same time and all open at (100, 100). A window that shows nowhere
/// on screen may draw no animation frames, so its read-back keeps an old picture.
///
/// - `open`: the motion suites' window, at the floating level, above the still-read windows
///   (`CoverEdgeTests.shown`, which stay at the normal level).
/// - `shown`: whether some of the window shows on screen, for the logs, so a red run tells a
///   covered window from an app fault.
/// - `WindowTurn` (the `.windowTurn` trait): one motion test at a time has its window up, on a
///   main thread that is quiet (`QuietMainThread`). `.longPictures`: a picture test takes the turn too.
@MainActor enum TestWindow {
    /// A borderless window with `content`, at the floating level, in front.
    static func open(size: CGSize, _ content: some View) -> NSWindow {
        let window = make(size: size)
        show(window, content)
        return window
    }

    /// `open` in two steps, for a rig that must fill its own parts before the content is made:
    /// the window, not shown yet.
    static func make(size: CGSize) -> NSWindow {
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: 100, y: 100), size: size), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = .floating
        return window
    }

    /// Puts `content` in `window` and brings it to the front.
    static func show(_ window: NSWindow, _ content: some View) {
        window.contentView = NSHostingView(rootView: content)
        window.contentView?.wantsLayer = true
        window.orderFrontRegardless()
    }

    /// AppKit's `occlusionState` has `.visible`: some of the window shows on screen.
    static func shown(_ window: NSWindow) -> Bool { window.occlusionState.contains(.visible) }

    /// One mark per read, 1 shown or 0 hidden, printed as one line by `print`.
    @MainActor final class Reads {
        private(set) var marks = ""
        func record(_ window: NSWindow) { marks += TestWindow.shown(window) ? "1" : "0" }
        /// "TestWindow <what>: shown per read 1111 (0 hidden of 4)".
        func print(_ what: String) {
            let hidden = marks.filter { $0 == "0" }.count
            Swift.print("TestWindow \(what): shown per read \(marks.isEmpty ? "-" : marks) (\(hidden) hidden of \(marks.count))")
        }
    }
}

/// One motion test at a time: a test holds the turn while it runs; the others wait for it without
/// holding the main actor (a continuation). The turn is given back on both ways out, so a test
/// that throws or fails gives it back too. A test that already holds it (a scope inside a scope) does
/// not wait for itself.
///
/// #1482: a long picture test of another suite held the main thread for 9 to 16 s while a motion
/// test ran, and the fade or glide was over before the first read. So the long picture suites take
/// the turn too (`.longPictures`), and a motion test (`quiet`) starts only on a quiet main thread.
enum WindowTurn {
    @TaskLocal static var held = false

    @MainActor private static var busy = false
    @MainActor private static var waiting: [CheckedContinuation<Void, Never>] = []
    @MainActor private static let mainThread = QuietMainThread()

    @MainActor private static func take() async {
        guard busy else { busy = true; return }
        await withCheckedContinuation { waiting.append($0) }  // `busy` stays true: the giver hands it over
    }

    @MainActor private static func give() {
        if waiting.isEmpty { busy = false } else { waiting.removeFirst().resume() }
    }

    /// The quiet wait before `test`, with one line of what it and the turn cost.
    @MainActor private static func waitForQuiet(_ test: String, turn: Double) async throws {
        let wait = try await mainThread.wait()
        print("WindowTurn \(test): waited \(String(format: "%.2f", turn)) s for the turn, "
            + "\(String(format: "%.2f", wait.seconds)) s for a quiet main thread (looks: \(wait.looks))")
        if wait.gaveUp {
            print("WindowTurn \(test): the main thread was not quiet in \(Int(QuietMainThread.limit)) s of looks; "
                + "this test and the ones after it run without the wait")
        }
    }

    /// Runs `body` while holding the turn; for `quiet`, once the main thread is quiet.
    static func run(_ test: String, quiet: Bool, _ body: @Sendable () async throws -> Void) async throws {
        if held { return try await body() }
        let asked = CACurrentMediaTime()
        await take()
        do {
            if quiet { try await waitForQuiet(test, turn: CACurrentMediaTime() - asked) }
            try await $held.withValue(true) { try await body() }
        } catch {
            await give()
            throw error
        }
        await give()
    }
}

/// Waits until no other test holds the main thread (#1482): short looks, 1/60 s apart, of which
/// none comes `late` for `calm` seconds. Once it was quiet, a wait is one look, until a look comes
/// late again.
@MainActor final class QuietMainThread {
    /// A look this long or longer came late: something held the main thread.
    static let late = 0.5
    /// This long without a late look is quiet.
    static let calm = 2.0
    /// The most a wait takes, so it never hangs the run. A late look counts as `late` seconds: its
    /// time is the other tests' work, and at the start of a run one look takes all of the first
    /// wave of tests (about 15 minutes).
    static let limit = 60.0

    struct Wait: Equatable { var seconds = 0.0, looks = 0, gaveUp = false }

    private var quiet = false, gaveUp = false
    /// One look: sleeps 1/60 s and gives the seconds until the main thread was free again.
    private let look: @MainActor () async throws -> Double

    init(look: @escaping @MainActor () async throws -> Double = QuietMainThread.realLook) { self.look = look }

    static func realLook() async throws -> Double {
        let start = CACurrentMediaTime()
        try await Task.sleep(nanoseconds: 16_666_667)
        return CACurrentMediaTime() - start
    }

    func wait() async throws -> Wait {
        var out = Wait(), calm = 0.0, spent = 0.0
        while true {
            let took = try await look()
            out.seconds += took
            out.looks += 1
            if gaveUp { return out }  // an earlier wait reached the limit
            if took >= Self.late { quiet = false; calm = 0 } else { calm += took }
            if quiet || calm >= Self.calm { quiet = true; return out }
            spent += min(took, Self.late)
            if spent >= Self.limit { gaveUp = true; out.gaveUp = true; return out }
        }
    }
}

/// `.windowTurn` on a suite: each of its tests holds the `WindowTurn` while it runs, and starts on a
/// quiet main thread. `.longPictures`: the turn only, for a suite with a test that holds the main
/// thread for more than 1 s.
struct WindowTurnTrait: SuiteTrait, TestTrait, TestScoping {
    var quiet = true
    var isRecursive: Bool { true }

    func scopeProvider(for test: Test, testCase: Test.Case?) -> WindowTurnTrait? {
        test.isSuite ? nil : self
    }

    func provideScope(for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void) async throws {
        try await WindowTurn.run(test.name, quiet: quiet, function)
    }
}

extension Trait where Self == WindowTurnTrait {
    /// One test of the motion window suites at a time (`WindowTurn`).
    static var windowTurn: Self { WindowTurnTrait() }
    /// A suite with a long picture test: never at the same time as a motion window test.
    static var longPictures: Self { WindowTurnTrait(quiet: false) }
}
