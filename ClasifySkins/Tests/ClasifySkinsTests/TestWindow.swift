import AppKit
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
/// - `WindowTurn` (the `.windowTurn` trait): one motion test at a time has its window up.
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
enum WindowTurn {
    @TaskLocal static var held = false

    @MainActor private static var busy = false
    @MainActor private static var waiting: [CheckedContinuation<Void, Never>] = []

    @MainActor private static func take() async {
        guard busy else { busy = true; return }
        await withCheckedContinuation { waiting.append($0) }  // `busy` stays true: the giver hands it over
    }

    @MainActor private static func give() {
        if waiting.isEmpty { busy = false } else { waiting.removeFirst().resume() }
    }

    /// Runs `body` while holding the turn.
    static func run(_ body: @Sendable () async throws -> Void) async throws {
        if held { return try await body() }
        await take()
        do {
            try await $held.withValue(true) { try await body() }
        } catch {
            await give()
            throw error
        }
        await give()
    }
}

/// `.windowTurn` on a suite: each of its tests holds the `WindowTurn` while it runs.
struct WindowTurnTrait: SuiteTrait, TestTrait, TestScoping {
    var isRecursive: Bool { true }

    func scopeProvider(for test: Test, testCase: Test.Case?) -> WindowTurnTrait? {
        test.isSuite ? nil : self
    }

    func provideScope(for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void) async throws {
        try await WindowTurn.run(function)
    }
}

extension Trait where Self == WindowTurnTrait {
    /// One test of the motion window suites at a time (`WindowTurn`).
    static var windowTurn: Self { WindowTurnTrait() }
}
