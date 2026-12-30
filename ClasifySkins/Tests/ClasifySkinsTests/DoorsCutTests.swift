import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1459: Center on Cover Flow in the main menu, and a second press while the doors still open. On
/// the phone, the covers on the menu's right half slid left over the left half, and Cover Flow came
/// in from the right: the doors were drawn as a push. These tests read a real window. The menu's
/// copy that opens the doors (`PocketScreen.doorsMenu`) has a blue cover, and the old main menu under
/// Cover Flow, which must not show, has a green one, and its blue row is the last one, not the first.
/// Red marks are the left edges of the screens. The library has albums, with grey covers.
@MainActor @Suite(.serialized, .windowTurn) struct DoorsCutTests {
    typealias Move = ReduceMotionOffMoveTests

    struct Scene: View {
        @ObservedObject var model: Move.Model
        let driver: MoveDriver
        let mode: ColorScheme
        let art: Artwork
        /// The control for `after`: a door that never leaves, 30 points open.
        var stays = false
        var body: some View {
            PocketScreen(state: model.state, bezel: false)
                .environment(\.pocketMeasures, .phone)
                .environment(\.moveDriver, driver)
                .environment(\.moveMarker, { AnyView(Color(red: 1, green: 0, blue: 0)) })
                .environment(\.artwork, art)
                .modifier(PhonePalette(state: model.state))
                .environment(\.colorScheme, mode)
                .environment(\.reduceMotionOverride, false)
                .frame(width: Pocket.screenWidth, height: Move.size.height, alignment: .topLeading)
                .overlay {
                    if stays && model.state.top.screen != .main { Color.blue.offset(x: Pocket.paneWidth + 30) }
                }
                .clipped()
        }
    }

    /// The middle of the screen: the right door's left edge at rest.
    static let middle = Double(Pocket.paneWidth)

    /// One window read: the seconds since the first press, the left edges in points of the door's
    /// blue cover and the old menu's green one (nil: not drawn), how blue the old menu's selected
    /// row is (0 without `oldRow`), the red marks, and how far the clock had the doors open (0...1):
    /// `open` one tick before the read, `now` when the picture was taken. `clock`: the seconds of
    /// the doors' move on the move clock one tick before the read, so the picture shows that or later.
    /// `second`: the same for the second press's own move.
    struct Read {
        let time: Double, clock: Double, second: Double, open: Double, now: Double, door: Double?, old: Double?, oldRow: Int, marks: [Double], image: CGImage
    }

    /// A picture's colors, RGBA, top row first.
    struct Pixels {
        let width: Int, height: Int, bytes: [UInt8]
        init(_ image: CGImage) {
            width = image.width; height = image.height
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            let ctx = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            ctx?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            self.bytes = bytes
        }
        /// The first column, in points, of the row under the list and the gloss where the color
        /// part `c` is `by` over the two others.
        @MainActor func left(_ c: Int, by: Int) -> Double? {
            let row = height * 9 / 10
            return (0..<width).first { x in
                let i = (row * width + x) * 4
                return (0..<3).allSatisfy { $0 == c || Int(bytes[i + c]) - Int(bytes[i + $0]) > by }
            }.map { Double($0) * Move.size.width / Double(width) }
        }
        /// Blue over red in the middle of the pane, at `y` (a part of the screen's height).
        func blue(at y: Double) -> Int {
            let i = (min(height - 1, Int(y * Double(height))) * width + width / 4) * 4
            return Int(bytes[i + 2]) - Int(bytes[i])
        }
    }

    /// `oldRow`: the height of the old menu's selected row, as a part of the screen.
    static func read(_ image: CGImage, at time: Double, clock: Double = 0, second: Double = 0,
                     open: Double = 0, now: Double = 0, oldRow: Double? = nil) -> Read {
        let pixels = Pixels(image)
        return Read(time: time, clock: clock, second: second, open: open, now: now, door: pixels.left(2, by: 80), old: pixels.left(1, by: 25),
                    oldRow: oldRow.map { pixels.blue(at: $0) } ?? 0, marks: Move.markers(image), image: image)
    }

    /// The middle of the selected row in the pane, as a part of the screen's height.
    static func selectedRow(_ image: CGImage) -> Double? {
        let pixels = Pixels(image)
        let rows = (0..<100).map { (Double($0) + 0.5) / 100 }.filter { pixels.blue(at: $0) > 80 }
        guard let first = rows.first, let last = rows.last else { return nil }
        return (first + last) / 2
    }

    /// The mean difference of two pictures, 0...255.
    static func difference(_ a: CGImage, _ b: CGImage) -> Double {
        let a = CoverEdgeTests.Grey(a).values, b = CoverEdgeTests.Grey(b).values
        guard a.count == b.count, !a.isEmpty else { return 255 }
        return zip(a, b).reduce(0) { $0 + abs($1.0 - $1.1) } / Double(a.count)
    }

    /// The main menu, Center on Cover Flow, and `second` (the state after the second press) `after`
    /// seconds later. Reads the window for 1.3 s from the first press, and 1 s from the second, on
    /// the real clock; on a stalled machine longer, until two reads are past both moves' ends on the move clock.
    /// `early`: whole-screen moves before the first press, 0.1 s apart, so none has ended at the next.
    static func open(_ name: String, mode: ColorScheme = .light, after: Double = 0,
                     early: [(AppState) -> AppState] = [], stays: Bool = false, second: ((AppState) -> AppState)?) async throws -> [Read] {
        let green = try #require(PocketSnapshotTests.solidImage(red: 0, green: 1, blue: 0))
        let blue = try #require(PocketSnapshotTests.solidImage(red: 0, green: 0, blue: 1))
        let grey = try #require(PocketSnapshotTests.solidImage(red: 0.5, green: 0.5, blue: 0.5))
        func covers(_ cover: String) -> [ClasifyCore.Track] {
            [ClasifyCore.Track(id: cover, title: "T", artist: "A", duration: 100, coverID: cover)]
        }
        var state = PocketSnapshotTests().swipeLibrary().0  // twelve albums
        state.setupDone = true
        if mode == .dark { state.darkMode = .on }
        state.stack = [Frame(screen: .main)]
        state.top.sel = state.rows(for: state.top).count - 1
        state.mainArt = covers("green")
        let model = Move.Model(state: state, reduceMotion: false), driver = MoveDriver()
        let window = TestWindow.open(size: Move.size, Scene(
            model: model, driver: driver, mode: mode,
            art: Artwork { $0 == "green" ? green : $0 == "blue" ? blue : grey }, stays: stays))
        defer { window.orderOut(nil); window.close() }
        for _ in 0..<40 {
            driver.tick(at: CACurrentMediaTime())
            try await BrightnessFadeTests.wait(1.0 / 60)
        }
        let rest = read(try #require(CoverEdgeTests.windowImage(window)), at: 0)
        let oldRow = try #require(selectedRow(rest.image), "\(name): no selected row at rest")
        #expect(abs((rest.old ?? 0) - middle) < 2, "\(name): the menu's cover rests at \(String(describing: rest.old))")
        for move in early {
            model.state = move(model.state)
            for _ in 0..<6 {
                driver.tick(at: CACurrentMediaTime())
                try await BrightnessFadeTests.wait(1.0 / 60)
            }
        }
        let begun = CACurrentMediaTime()
        var opened = Move.go(model.state, to: [.main, .coverFlow])
        opened.mainArt = covers("blue")
        model.state = opened
        var images: [(time: Double, clock: Double, second: Double, open: Double, now: Double, image: CGImage)] = [], open = 0.0
        /// When a move began, on the move clock: the doors' move, or the second press's (`after` 1).
        func start(_ after: Int) -> Double? { driver.moves.first { $0.seq == opened.navSeq + after }?.start }
        /// The seconds of that move on the move clock; 0 until it begins.
        func clock(_ after: Int) -> Double { start(after).map { driver.now - $0 } ?? 0 }
        var cut: Double? = second == nil ? 0 : nil
        /// Fewer than two pictures are past both moves' ends.
        func short() -> Bool {
            let past = images.filter { $0.clock > Self.end && (second == nil || $0.second > Self.flightEnd) }
            return past.count < 2
        }
        while CACurrentMediaTime() - begun < max(1.3, after + 1) || (short() && CACurrentMediaTime() - begun < 10) {
            if cut == nil, let second, CACurrentMediaTime() - begun >= after {
                cut = CACurrentMediaTime() - begun
                model.state = second(model.state)
            }
            let before = open, seen = (clock(0), clock(1))
            driver.tick(at: CACurrentMediaTime())
            open = DoorsStage(side: -driver.progress(entering: opened.navSeq), forward: true).open
            try await BrightnessFadeTests.wait(1.0 / 120)
            // The second press's own move begins in this wait and brings the clock to its time
            // (`MoveClock.begin`), so the clock is read again: the picture shows that time (run
            // 52317213702: ticked at 188 ms of the move, drawn at about 317 ms, when the doors are gone).
            let drawn = DoorsStage(side: -driver.progress(entering: opened.navSeq), forward: true).open
            if let image = CoverEdgeTests.windowImage(window) {
                images.append((CACurrentMediaTime() - begun, seen.0, seen.1, before, drawn, image))
            }
        }
        let reads = images.map {
            read($0.image, at: $0.time, clock: $0.clock, second: $0.second, open: $0.open, now: $0.now, oldRow: oldRow)
        }
        for r in reads { save(r.image, name + String(format: "-%04d", Int(r.time * 1000))) }
        func text(_ x: Double?) -> String { x.map { String(format: "%.0f", $0) } ?? "-" }
        print("doors cut \(name): second press at \(Int((cut ?? 0) * 1000)) ms; ms:door/clock/drawn clock/old cover/old row/marks: "
              + reads.map { "\(Int($0.time * 1000)):\(text($0.door))/\(text(middle * (1 + $0.open)))/\(text(middle * (1 + $0.now)))/\(text($0.old))/\($0.oldRow)/" + $0.marks.map { String(format: "%.0f", $0) }.joined(separator: ",") }
                .joined(separator: " "))
        // When each move began, from the first press: a stalled Mac begins them late.
        func ms(_ seconds: Double) -> Int { Int(seconds * 1000) }
        let moves = driver.moves.filter { $0.seq >= opened.navSeq }.map { "\(ms($0.start - begun))+\(ms($0.length))" }
        let clocks = reads.map { "\(ms($0.time)):\(ms($0.clock))" }
        print("doors cut \(name) moves, begin+length ms: \(moves.joined(separator: " ")); ms:doors' clock ms: \(clocks.joined(separator: " "))")
        let presses = [(0, 0.0)] + (second == nil ? [] : [(1, cut ?? 0)])
        for (move, press) in presses {
            let began = start(move).map { $0 - begun }
            #expect(!beginsLate(began, press: press, reads: reads.map(\.time)),
                    "\(name): press \(move + 1) at \(press) s, its move began at \(String(describing: began)) s")
        }
        return reads
    }

    static func save(_ image: CGImage, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
            .write(to: URL(fileURLWithPath: dir).appendingPathComponent("doors-cut-\(name).png"))
    }

    static let album = "applemusic:album:f0"
    static func panel(_ s: AppState) -> AppState { Move.go(s, to: [.main, .coverFlow, .albumPanel(album: album)]) }

    /// Play on Cover Flow: the middle cover flies to Now Playing.
    static func now(_ s: AppState) -> AppState {
        var s = s
        s.current = TrackRef(playlist: album, track: "f0")
        return Move.go(s, to: [.main, .coverFlow, .now])
    }

    /// The doors' move is over: 0.5 s, and 0.35 s for a reading that comes late on a busy machine.
    static let end = DoorsStage.openTime + 0.35
    /// The cover's flight to Now Playing is over: 0.45 s from its own begin, and the same 0.35 s.
    static let flightEnd = PocketCoverFlow.leapTime + 0.35

    /// A move begins within 0.3 s of its press. A stalled Mac draws nothing meanwhile, so there it
    /// begins before the second read after the press. Nil: it never began.
    static func beginsLate(_ began: Double?, press: Double, reads: [Double]) -> Bool {
        guard let began else { return true }
        let after = reads.filter { $0 > press }
        return began - press > 0.3 && (after.count < 2 || began > after[1])
    }

    /// The reads after the doors' end, and those of them that still show the door or a screen that
    /// moves. The time is the move clock's: a stalled Mac begins the move late (run 52636430715: 3
    /// reads in 1.6 s, the door at 1213 ms exactly where the clock had it).
    /// `time`: another time of the read, with its own `end`.
    static func after(_ reads: [Read], by time: KeyPath<Read, Double> = \.clock,
                      end: Double = DoorsCutTests.end) -> (reads: [Read], door: [Read], moving: [Read]) {
        guard let last = reads.last?.image else { return ([], [], []) }
        let late = reads.filter { $0[keyPath: time] > end }
        return (late, late.filter { $0.door != nil }, late.filter { difference($0.image, last) >= 1 })
    }

    /// The doors as approved: the right door only goes right, Cover Flow stays in its place, the
    /// old menu never shows, and when the move is over (`end`) the doors are gone and nothing moves.
    /// `flight`: the second press is the cover's flight, and the screen moves until that is over (`flightEnd`).
    static func expectDoors(_ reads: [Read], _ name: String, flight: Bool = false) throws {
        let doors = reads.compactMap(\.door)
        #expect(!doors.isEmpty, "\(name): no read shows the door")
        #expect(doors.allSatisfy { $0 > middle - 2 }, "\(name): the right door went left: \(doors)")
        #expect(zip(doors, doors.dropFirst()).allSatisfy { $0 <= $1 + 2 }, "\(name): the right door went back: \(doors)")
        // The clock moves the doors, and nothing holds them back. A gone door is past the screen.
        for r in reads.drop(while: { $0.door == nil }) {
            #expect((r.door ?? 2 * middle) > middle * (1 + r.open) - 8, "\(name): the right door is late at \(r.time) s")
            #expect(r.door != nil || r.now > 0.85, "\(name): the right door went away at \(r.time) s")
        }
        let first = reads.firstIndex { $0.door != nil } ?? 0
        #expect(reads[first...].allSatisfy { $0.old == nil }, "\(name): the old menu's cover shows under Cover Flow")
        // The old menu's row shows until the door's copy covers it, so from the second read with the door.
        #expect(reads[first...].dropFirst().allSatisfy { $0.oldRow < 40 },
                "\(name): the old menu's list shows: \(reads[first...].map(\.oldRow))")
        #expect(reads.allSatisfy { $0.marks.allSatisfy { $0 <= 2 } }, "\(name): Cover Flow left its place")
        let after = Self.after(reads), still = flight ? Self.after(reads, by: \.second, end: flightEnd) : after
        #expect(after.reads.count >= 2 && still.reads.count >= 2, "\(name): no two reads after the end")
        for r in after.door { Issue.record("\(name): the door still shows at \(r.time) s, \(r.clock) s on the clock") }
        for r in still.moving { Issue.record("\(name): the screen still moves at \(r.time) s, \(r.clock) s on the clock") }
    }

    /// Where two pictures differ, for the log: the mean, and the box in pixels (x, y, right, bottom).
    static func change(_ a: CGImage, _ b: CGImage) -> String {
        let a = CoverEdgeTests.Grey(a), b = CoverEdgeTests.Grey(b)
        guard a.values.count == b.values.count, a.width == b.width else { return "other size" }
        var box = (a.width, a.height, 0, 0), sum = 0.0
        for i in a.values.indices {
            let by = abs(a.values[i] - b.values[i]), x = i % a.width, y = i / a.width
            sum += by
            if by > 3 { box = (min(box.0, x), min(box.1, y), max(box.2, x + 1), max(box.3, y + 1)) }
        }
        let mean = String(format: "%.2f", sum / Double(max(a.values.count, 1)))
        return box.2 > 0 ? "\(mean)@\(box.0),\(box.1),\(box.2),\(box.3)" : mean
    }

    /// Control: one press.
    @Test func onePressOpensTheDoors() async throws {
        let reads = try await Self.open("one", second: nil)
        try Self.expectDoors(reads, "one press")
        #expect(reads.contains { ($0.door ?? 0) > Self.middle + 5 }, "no read shows the door part way")
    }

    /// The fault: a second Center while the doors open turns the cover over into its song list.
    @Test(arguments: [0.03, 0.06, 0.13, 0.24]) func aSecondPressKeepsTheDoorsOpening(after: Double) async throws {
        let name = "two-\(Int(after * 1000))"
        try Self.expectDoors(try await Self.open(name, after: after, second: Self.panel), name)
    }

    /// The same in Dark Mode, and with Play as the second press: the cover flies to Now Playing.
    @Test func aSecondPressInTheDark() async throws {
        try Self.expectDoors(try await Self.open("dark", mode: .dark, after: 0.13, second: Self.panel), "dark")
    }
    /// The flight is judged from its own begin: in run 52652197872 the Mac began it 124 ms after the
    /// press, and the song's text came to full strength just before 884 ms, near the old limit (850 ms
    /// from the first press). `open` checks that it begins in time.
    @Test func playWhileTheDoorsOpen() async throws {
        let reads = try await Self.open("play", after: 0.13, second: Self.now)
        if let last = reads.last?.image {
            let changes = reads.filter { $0.time > 0.6 }.map { "\(Int($0.time * 1000)):\(Self.change($0.image, last))" }
            print("doors cut play changes, ms:mean@box: \(changes.joined(separator: " "))")
        }
        try Self.expectDoors(reads, "play", flight: true)
    }

    /// Control for `after`: a door that really stays is found, in each read after the end.
    @Test func aDoorThatStaysIsFound() async throws {
        let after = Self.after(try await Self.open("stays", stays: true, second: nil))
        #expect(after.reads.count >= 2)
        #expect(after.door.count == after.reads.count, "\(after.door.count) of \(after.reads.count) reads show the door that stays")
    }

    /// The reads of the stalled Mac: by the wall time the door is late, by the move clock it is not.
    /// The same door, and a screen that still moves, after the end on the clock are found.
    @Test func aStalledMacIsNotALateDoor() throws {
        let white = try #require(PocketSnapshotTests.solidImage(red: 1, green: 1, blue: 1))
        let black = try #require(PocketSnapshotTests.solidImage(red: 0, green: 0, blue: 0))
        func read(_ time: Double, clock: Double, door: Double?, _ image: CGImage) -> Read {
            Read(time: time, clock: clock, second: clock - 0.2, open: 0, now: 0, door: door, old: nil, oldRow: 0, marks: [], image: image)
        }
        let stalled = [read(0.419, clock: 0, door: 150, white), read(1.213, clock: 0, door: 176, white),
                       read(1.574, clock: 0.2, door: nil, black)]
        let ended = [read(2.3, clock: 0.9, door: nil, black), read(2.4, clock: 1, door: nil, black)]
        let wall = Self.after(stalled, by: \.time)
        #expect(wall.door.count == 1 && wall.moving.count == 1)
        let clock = Self.after(stalled + ended)
        #expect(clock.reads.count == 2 && clock.door.isEmpty && clock.moving.isEmpty)
        let stays = Self.after(stalled + [read(2.2, clock: 0.86, door: 176, white)] + ended)
        #expect(stays.door.count == 1 && stays.moving.count == 1)
        // The flight, begun 0.2 s after the doors: text that still fades 0.82 s into it is found, at 0.7 s not.
        let fades = [read(2.3, clock: 0.9, door: nil, white), read(2.5, clock: 1.02, door: nil, white), read(2.6, clock: 1.1, door: nil, black)]
        let flight = Self.after(fades, by: \.second, end: Self.flightEnd)
        #expect(flight.reads.count == 2 && flight.moving.count == 1)
    }

    /// Control for `beginsLate`: a move that begins late, or never, is found; one that a stalled Mac
    /// holds back until its next picture is not late.
    @Test func aMoveThatBeginsLateIsFound() {
        #expect(!Self.beginsLate(0.289, press: 0.165, reads: [0.116, 0.165, 0.36, 0.445]))
        #expect(!Self.beginsLate(1.1, press: 0, reads: [0.419, 1.213, 1.574]))
        #expect(Self.beginsLate(0.5, press: 0.1, reads: [0.15, 0.2, 0.3, 0.4, 0.55]))
        #expect(Self.beginsLate(nil, press: 0.1, reads: [0.15, 0.2, 0.3, 0.4, 0.55]))
    }

    /// Cover Flow's glass after a second press: it stays under the song panel and under Now Playing
    /// that the cover flew to, only while the doors or the old main menu under it are there (its
    /// removal can end after the doors' time) and only on the move clock. It goes
    /// after MENU, and never stays under Now Playing opened from another place.
    @Test func theGlassStaysOnlyWhileTheDoorsAreThere() {
        func stays(_ s: AppState, gone: Bool = false, menuGone: Bool = true, clocked: Bool = true) -> Bool {
            PocketScreen.glassStays(s, opened: gone ? s.wholeSeq : s.wholeSeq - 1,
                                    gone: menuGone ? s.wholeSeq - 1 : s.wholeSeq - 2, under: s.wholeSeq - 1, clocked: clocked)
        }
        var s = PocketSnapshotTests().swipeLibrary().0
        s.stack = [Frame(screen: .main)]
        s = Move.go(s, to: [.main, .coverFlow])
        for cut in [Self.panel(s), Self.now(s)] {
            #expect(stays(cut) && !stays(cut, gone: true) && !stays(cut, clocked: false))
            #expect(stays(cut, gone: true, menuGone: false), "the old main menu shows for a frame")
        }
        #expect(!stays(Move.go(s, to: [.main])))  // MENU
        // If SwiftUI never said that the old menu is gone, leaving Cover Flow still ends the glass.
        #expect(!stays(Move.go(Self.panel(s), to: [.main]), gone: true, menuGone: false))
        #expect(!stays(Move.go(Self.now(s), to: [.main, .now])))  // from the main menu
        #expect(!stays(Move.go(Self.now(s), to: [.main, .tracks(playlist: Playlist.likedSongsID), .now])))
        var other = Self.now(s)
        other.current = TrackRef(playlist: Playlist.likedSongsID, track: "f1")  // not the middle album: a push
        #expect(!stays(other))
    }

    /// Once the doors are gone, the song panel is drawn as when it opens from Cover Flow at rest,
    /// where the glass went away long before: the edges, where a glass left behind shows, too.
    @Test func afterTheDoorsTheGlassIsAsToday() async throws {
        let cutReads = try await Self.open("rest-cut", after: 0.06, second: Self.panel)
        let restReads = try await Self.open("rest-late", after: 0.8, second: Self.panel)
        // In, MENU and in again, each before the last move ends: more than one old screen is on its
        // way out, and the glass must not wait for one for good.
        let againReads = try await Self.open("rest-again", after: 0.06, early: [
            { Move.go($0, to: [.main, .coverFlow]) }, { Move.go($0, to: [.main]) },
        ], second: Self.panel)
        let rest = Pixels(try #require(restReads.last?.image)).bytes
        for (name, reads) in [("cut", cutReads), ("again", againReads)] {
            let bytes = Pixels(try #require(reads.last?.image)).bytes
            let differ = zip(bytes, rest).filter { abs(Int($0) - Int($1)) > 2 }.count
            print("doors cut glass \(name): \(differ) of \(bytes.count) bytes differ from the panel opened at rest")
            #expect(bytes.count == rest.count && differ == 0, "\(name)")
        }
    }

    /// The cause of the late door, on its own: a view with the door's place inside another move's
    /// animation. `plain` is the door as it was, which SwiftUI moves late (the control).
    struct HalfScene: View {
        @ObservedObject var model: HalfModel
        let plain: Bool
        var side = 1.0
        var body: some View {
            Color.black.overlay(alignment: .topLeading) {
                Group {
                    if plain {
                        Color.blue.offset(x: model.open * Pocket.paneWidth)
                    } else {
                        Color.blue.modifier(DoorHalf(side: side)).environment(\.doorsStage, stage)
                    }
                }
                .frame(width: Move.size.width, height: Move.size.height)
            }
            .frame(width: Move.size.width, height: Move.size.height).clipped()
            .animation(.linear(duration: 3), value: model.open)
        }
        private var stage: DoorsStage {
            var stage = DoorsStage()
            stage.open = model.open
            return stage
        }
    }
    final class HalfModel: ObservableObject { @Published var open = 0.0 }

    @Test(arguments: [true, false]) func anotherMovesAnimationDoesNotMoveTheDoor(plain: Bool) async throws {
        let model = HalfModel()
        let window = TestWindow.open(size: Move.size, HalfScene(model: model, plain: plain))
        defer { window.orderOut(nil); window.close() }
        try await BrightnessFadeTests.wait(0.3)
        model.open = 1
        try await BrightnessFadeTests.wait(0.3)
        let image = try #require(CoverEdgeTests.windowImage(window))
        let x = try #require(Pixels(image).left(2, by: 80))
        print("doors cut half \(plain ? "plain" : "door"): \(x) pt, 0.3 s after its place went to \(Self.middle)")
        #expect(plain ? x < Self.middle - 30 : abs(x - Self.middle) < 2)
    }

    /// The doors' halves as before #1459 (the control for `DoorHalf` at fixed clock times).
    struct OldHalf: ViewModifier {
        let side: Double, stage: DoorsStage
        func body(content: Content) -> some View {
            content.offset(x: side * stage.open * Pocket.paneWidth).opacity(side < 0 ? 1 - stage.open : 1)
        }
    }

    /// One press looks as before: at fixed clock times, the main menu in each half is the same
    /// picture, byte for byte, as with the old code.
    @Test func onePressLooksAsBeforeAtEachClockTime() throws {
        let grey = try #require(PocketSnapshotTests.solidImage(red: 0.5, green: 0.6, blue: 0.7))
        var state = PocketSnapshotTests().swipeLibrary().0
        state.setupDone = true
        state.stack = [Frame(screen: .main)]
        func bytes(_ view: some View) throws -> [UInt8] {
            let renderer = ImageRenderer(content: view.frame(width: Pocket.screenWidth, height: Pocket.screenHeight).clipped())
            renderer.scale = CGFloat(PocketSnapshotTests.Snapshot.scale)
            return Pixels(try #require(renderer.cgImage)).bytes
        }
        for forward in [true, false] {
            let length = forward ? DoorsStage.openTime : DoorsStage.closeTime
            for time in stride(from: 0, through: length, by: 1.0 / 60) {
                let stage = DoorsStage(side: forward ? -time / length : 1 - time / length, forward: forward)
                for side in [-1.0, 1] {
                    let menu = PocketScreen(state: state, doorsOnly: true)
                        .environment(\.artwork, Artwork { _ in grey }).environment(\.animationTime, 1)
                        .environment(\.doorsStage, DoorsStage())
                    let old = try bytes(menu.modifier(OldHalf(side: side, stage: stage)))
                    let new = try bytes(menu.modifier(DoorHalf(side: side)).environment(\.doorsStage, stage))
                    let differ = zip(old, new).filter { $0 != $1 }.count
                    #expect(old.count == new.count && differ == 0,
                            "\(forward ? "open" : "close") \(Int(time * 1000)) ms, side \(side): \(differ) bytes differ")
                }
            }
        }
    }

    /// A screen at rest has shut doors, its title bar and its names, whichever way the last move
    /// went: Cover Flow after MENU on its song panel keeps the doors' kind, with the way back.
    @Test(arguments: [true, false]) func aScreenAtRestHasShutDoors(forward: Bool) {
        let rest = DoorsStage(side: 0, forward: forward)
        #expect(abs(rest.open) < DoorHalf.shut && abs(rest.headerY) < 0.001 && rest.names == 1, "\(rest)")
    }

    /// The left door's fade is not animated either: half open, it is half faded at once.
    @Test func anotherMovesAnimationDoesNotFadeTheDoorLate() async throws {
        let model = HalfModel()
        let window = TestWindow.open(size: Move.size, HalfScene(model: model, plain: false, side: -1))
        defer { window.orderOut(nil); window.close() }
        try await BrightnessFadeTests.wait(0.3)
        model.open = 0.5
        try await BrightnessFadeTests.wait(0.3)
        let image = try #require(CoverEdgeTests.windowImage(window))
        let blue = Pixels(image).blue(at: 0.9)
        print("doors cut half fade: blue \(blue) of 255, 0.3 s after it went to half")
        #expect(blue > 90 && blue < 165)
    }

    /// MENU while the doors open: the doors close again over Cover Flow. The menu's cover is never
    /// left of its place, and the menu is at rest at the end.
    @Test func menuWhileTheDoorsOpenClosesThem() async throws {
        let reads = try await Self.open("menu", after: 0.13) { Move.go($0, to: [.main]) }
        #expect(reads.allSatisfy { ($0.door ?? Self.middle) > Self.middle - 2 })
        #expect(reads.drop { $0.door == nil }.allSatisfy { $0.door != nil || $0.now > 0.85 }, "the right door went away while it opens")
        #expect(abs((reads.last?.door ?? 0) - Self.middle) < 2)
    }
}
