import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// The iPhone's Dark Mode in a real window, frame by frame: the first frame is dark; and when the
/// iPhone changes its mode while a screen moves, the entering screen has the new look at once, and
/// nothing has the old look when the move is over.
@MainActor @Suite(.serialized, .windowTurn) struct DarkModeWindowTests {
    typealias Move = ReduceMotionOffMoveTests

    final class Model: ObservableObject {
        @Published var state: AppState
        @Published var system: ColorScheme
        init(_ state: AppState, _ system: ColorScheme) { self.state = state; self.system = system }
    }

    /// The phone's push, over ten hours; the clock steps by 1/80 of it. SwiftUI takes the leaving
    /// screen away when its own animation ends on the wall clock, and in a full run one read takes up
    /// to 3 s (run 51951288531: a push of 1.2 s was over after 6 reads, before the change). So long,
    /// the parts that SwiftUI moves on the wall clock stay at their start, the same in both runs.
    static let pushTime = 36_000.0, step = pushTime / 80

    static func measures(_ time: Double) -> PocketMeasures {
        var m = PocketMeasures.phone
        m.push = PushTiming(time: time, curve: PushTiming.phone.curve)
        return m
    }

    struct Scene: View {
        @ObservedObject var model: Model
        let driver: MoveDriver
        var push = DarkModeWindowTests.pushTime
        var body: some View {
            PocketScreen(state: model.state, bezel: false)
                .modifier(PhonePalette(state: model.state))
                .environment(\.colorScheme, model.system)
                .environment(\.pocketMeasures, DarkModeWindowTests.measures(push))
                .environment(\.moveDriver, driver)
                .environment(\.moveMarker, { AnyView(Color(red: 1, green: 0, blue: 0)) })
                .environment(\.reduceMotionOverride, false)
                .environment(\.animationTime, 1)
                .frame(width: Pocket.screenWidth, height: PocketMeasures.phone.screenHeight, alignment: .topLeading)
                .clipped()
        }
    }

    /// One window read: the move marker's place (the entering screen's left edge) and the share of
    /// light pixels (grey over 150: light glass, or light text on dark glass), in the whole window
    /// and in the entering screen.
    struct Read { let x: Double?, light: Double, entering: Double }

    static func read(_ image: CGImage) -> Read {
        let grey = CoverEdgeTests.Grey(image)
        let x = Move.markers(image).first { $0 > 10 && $0 < Move.size.width - 10 }
        /// The share of light pixels from column `left` to the right edge.
        func light(from left: Int) -> Double {
            var n = 0
            for row in 0..<grey.height { for column in left..<grey.width where grey[column, row] > 150 { n += 1 } }
            return Double(n) / Double((grey.width - left) * grey.height)
        }
        let edge = Int((((x ?? 0) + 2) * Double(grey.width) / Move.size.width).rounded(.up))  // past the marker
        return Read(x: x, light: light(from: 0), entering: light(from: edge))
    }

    static func at(_ screens: [Screen]) -> AppState {
        var s = Move.at(screens)
        s.setupDone = true
        return s
    }

    /// The move from `from` to `to` on a stepped clock, one read per step. The iPhone changes to
    /// `mode` before step `flip`; nil = it has that mode from the start (the control).
    static func reads(_ from: [Screen], _ to: [Screen], _ mode: ColorScheme, flip: Int?, name: String) async throws -> [Read] {
        let model = Model(at(from), flip == nil ? mode : mode == .dark ? .light : .dark)
        let driver = MoveDriver()
        let window = TestWindow.open(size: Move.size, Scene(model: model, driver: driver))
        defer { window.orderOut(nil); window.close() }
        for _ in 0..<30 {
            driver.tick(at: CACurrentMediaTime())
            try await BrightnessFadeTests.wait(1.0 / 60)
        }
        model.state = Move.go(model.state, to: to)
        var reads: [Read] = [], clock: Double?
        for step in 0..<28 {
            if step == flip { model.system = mode }
            if clock == nil, let begun = driver.moves.first(where: { $0.seq == model.state.navSeq }) {
                clock = max(begun.start, driver.now)
            } else if let c = clock {
                clock = c + Self.step
            }
            driver.tick(at: clock ?? CACurrentMediaTime())
            try await BrightnessFadeTests.wait(1.0 / 60)
            guard let image = CoverEdgeTests.windowImage(window) else { continue }
            reads.append(read(image))
            if step == 9 || step == 12 || step == 24 { save(image, "\(name)-\(mode)-\(flip == nil ? "from-start" : "changed")-\(step)") }
        }
        print("Dark Mode \(name) \(mode) \(flip == nil ? "from the start" : "changed in the move"): "
              + reads.map { ($0.x.map { String(format: "%.0f", $0) } ?? "-") + String(format: ":%.3f:%.3f", $0.light, $0.entering) }.joined(separator: " "))
        return reads
    }

    static func save(_ image: CGImage, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
            .write(to: URL(fileURLWithPath: dir).appendingPathComponent("dark-mode-window-\(name).png"))
    }

    /// The window after the move from `from` to `to`, on the real clock: the push takes `time` seconds,
    /// so SwiftUI has taken the leaving screen away. `changed`: the iPhone changes to `mode` in the move.
    static func end(_ from: [Screen], _ to: [Screen], _ mode: ColorScheme, changed: Bool, name: String) async throws -> CGImage {
        let time = 4.0
        let model = Model(at(from), !changed ? mode : mode == .dark ? .light : .dark)
        let driver = MoveDriver()
        let window = TestWindow.open(size: Move.size, Scene(model: model, driver: driver, push: time))
        defer { window.orderOut(nil); window.close() }
        func run(until end: Double) async throws {
            repeat {
                driver.tick(at: CACurrentMediaTime())
                try await BrightnessFadeTests.wait(1.0 / 60)
            } while CACurrentMediaTime() < end
        }
        try await run(until: CACurrentMediaTime() + 0.5)
        model.state = Move.go(model.state, to: to)
        let begun = CACurrentMediaTime()
        try await run(until: begun + time * 0.2)
        #expect(driver.running && CACurrentMediaTime() < begun + time * 0.8, "\(name) \(mode): the look did not change in the move")
        model.system = mode
        try await run(until: CACurrentMediaTime() + time * 1.5)
        #expect(!driver.running, "\(name) \(mode): the move is not over")
        let image = try #require(CoverEdgeTests.windowImage(window))
        save(image, "\(name)-\(mode)-\(changed ? "changed" : "from-start")-end")
        return image
    }

    /// The whole-screen push (main menu, half screen) and the push between two lists. From the
    /// second read after the change, the entering screen has the light pixels of the same frame of a
    /// phone that had the new mode from the start.
    ///
    /// CLA-410: parts of the leaving screen (its list, its title) keep the old look until the push
    /// ends, 0.28 s at most. Accepted for now, so the leaving screen is not checked in the move.
    @Test(arguments: [("whole", [Screen.main], [Screen.main, .settings]),
                      ("lists", [.main, .settings], [.main, .settings, .settingsGroup(.screen)])])
    func aChangeInTheMiddleOfAPushShowsOnTheEnteringScreen(name: String, from: [Screen], to: [Screen]) async throws {
        let flip = 10
        for mode in [ColorScheme.dark, .light] {
            let control = try await Self.reads(from, to, mode, flip: nil, name: name)
            let changed = try await Self.reads(from, to, mode, flip: flip, name: name)
            let after = changed.dropFirst(flip + 2).filter { $0.x != nil }
            #expect(after.count >= 8, "\(name) \(mode): too few reads in the move after the change: \(after.count)")
            for read in after {
                let x = try #require(read.x)
                let same = try #require(control.filter { $0.x != nil }.min { abs($0.x! - x) < abs($1.x! - x) }, "\(name) \(mode): no control read in the move")
                #expect(abs(read.entering - same.entering) < 0.004, "\(name) \(mode) at \(x) pt: light share \(read.entering), with the mode from the start \(same.entering)")
            }
        }
    }

    /// The other half of CLA-410: when the push is over, no part has the old look, also not the title.
    @Test(arguments: [("whole", [Screen.main], [Screen.main, .settings]),
                      ("lists", [.main, .settings], [.main, .settings, .settingsGroup(.screen)])])
    func noOldLookIsLeftWhenThePushIsOver(name: String, from: [Screen], to: [Screen]) async throws {
        for mode in [ColorScheme.dark, .light] {
            let control = CoverEdgeTests.Grey(try await Self.end(from, to, mode, changed: false, name: name))
            let changed = CoverEdgeTests.Grey(try await Self.end(from, to, mode, changed: true, name: name))
            try #require(control.values.count == changed.values.count)
            let old = zip(control.values, changed.values).filter { abs($0 - $1) > 25 }.count
            #expect(old == 0, "\(name) \(mode): \(old) pixels are not as on a phone that had the mode from the start")
        }
    }

    /// No light frame at the start: the first reads of a new window on a dark iPhone.
    @Test func theFirstFrameIsDark() async throws {
        let window = TestWindow.open(size: Move.size, Scene(model: Model(Self.at([.main, .settings]), .dark), driver: MoveDriver()))
        defer { window.orderOut(nil); window.close() }
        var shares: [Double] = []
        for _ in 0..<20 {
            if let image = CoverEdgeTests.windowImage(window) { shares.append(Self.read(image).light) }
            try await BrightnessFadeTests.wait(1.0 / 60)
        }
        #expect(shares.count >= 10, "too few window reads: \(shares.count)")
        #expect((shares.max() ?? 1) < 0.2, "a light frame: \(shares)")
    }

    /// The app's own report (`LookReport`, on `PhoneDevice`), with the reducer behind it, in a window
    /// whose appearance changes as the system changes it.
    @MainActor final class Reports: ObservableObject {
        @Published var state = DarkModeWindowTests.at([.main])
        var sent: [Bool] = []
        func send(_ action: Action) { _ = reduce(&state, action, Dependencies(now: { 100 }, random: { _ in 0 })) }
    }

    struct Reporter: View {
        @ObservedObject var app: Reports
        var body: some View {
            Color.gray.modifier(LookReport(state: app.state) { dark in
                app.sent.append(dark)
                app.send(.systemLook(dark: dark))
            })
        }
    }

    /// The lock screen card's look on Auto at the three moments: the launch, a change in front, and
    /// back in front after a change in the background. No report comes from the background.
    @Test func theAppReportsTheIPhonesLook() async throws {
        let app = Reports()
        #expect(app.state.cardLook == .white && app.state.darkMode == .auto)
        let window = TestWindow.make(size: CGSize(width: 40, height: 40))
        func system(_ name: NSAppearance.Name) async throws {
            window.appearance = NSAppearance(named: name)
            try await BrightnessFadeTests.wait(0.2)
        }
        try await system(.darkAqua)
        TestWindow.show(window, Reporter(app: app))
        defer { window.orderOut(nil); window.close() }
        try await BrightnessFadeTests.wait(0.2)
        #expect(app.sent == [true] && app.state.cardLook == .dark, "launch on a dark iPhone: \(app.sent)")
        try await system(.aqua)
        #expect(app.sent == [true, false] && app.state.cardLook == .white, "a change in front: \(app.sent)")
        app.send(.appInactive)
        try await system(.darkAqua)
        #expect(app.sent == [true, false] && app.state.cardLook == .white, "in the background: \(app.sent)")
        app.send(.appActive)
        try await BrightnessFadeTests.wait(0.2)
        #expect(app.sent == [true, false, true] && app.state.cardLook == .dark, "in front again: \(app.sent)")
    }

    /// Screen On's dimmed copy (`DarkScreen`) draws the screen again with the environment it gets, so
    /// it has the look's colors.
    @Test func theDimmedCopyHasTheDarkColors() throws {
        let screen = PocketScreen(state: Self.at([.main, .settings]), bezel: false)
        func light(_ palette: PocketPalette) throws -> Double {
            var env = EnvironmentValues()
            env.pocketMeasures = .phone
            env.pocketPalette = palette
            let image = try #require(DarkScreen<PocketScreen>.dimmed(screen, env, size: Move.size, scale: 2))
            let grey = CoverEdgeTests.Grey(image).values
            return grey.reduce(0, +) / Double(grey.count)
        }
        let white = try light(.white), dark = try light(.dark)
        #expect(dark < white, "mean grey: Dark \(dark), White \(white)")
    }
}
