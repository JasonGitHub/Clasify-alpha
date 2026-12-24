#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif
import Testing
@testable import ClasifyCore

/// CLA-350: how much stack `reduce` uses, as a number. The reducer's debug stack frame came
/// near the 512 KB of a macOS test thread three times (CLA-187, CLA-306, #923). This test runs
/// a fixed list of actions on a thread whose 1 MB stack it owns and has filled with one byte,
/// then finds the deepest byte that changed: the high-water mark. Debug build, as the tests run.
/// On Linux the thread's own data (TLS) sits at the top of that stack too, so the number there
/// is a little higher.
@Suite struct ReducerStackTests {
    /// The actions: each main menu row opened, a playlist read and a song started, the buttons
    /// on Now Playing, a held MENU (`reduce` calls itself), Shuffle Songs with its read, Cover
    /// Flow on the phone with covers (a drag, a flick, a tap on the center cover), a launch and
    /// ticks.
    static func script() {
        let main = mainMenu()
        for row in 0..<main.rows(for: main.top).count {
            var s = main
            send(&s, .wheel(row), .select, .menu)
        }
        var s = playing()
        send(&s, .play, .next, .prev, .wheel(2), .select, .menu, .select, .tick)
        send(&s, .holdHome)
        var shuffle = mainMenu()
        let row = shuffle.rows(for: shuffle.top).firstIndex(of: .shuffleSongs) ?? 0
        send(&shuffle, .wheel(row), .select, .tracksLoaded(token: 1, playlist: Playlist.likedSongsID, tracks: liked.tracks))
        _ = coverFlow()
        var launch = afterSetup()
        send(&launch, .launch, .tick, .tick)
    }

    /// Cover Flow on the phone with covers loaded, so the finger paths run: a drag, a tap on the
    /// center cover (`flowFirst` makes it a select), a flick. Returns whether the tap opened the
    /// album panel, which `coverFlowRunsTheFingerPaths` checks.
    static func coverFlow() -> Bool {
        var flow = withCoverFlow(tenAlbums)
        flow.platform = .phone
        send(&flow, .select, now: 150)
        send(&flow, .flowDrag(travel: 0), .flowDrag(travel: 2.3), .flowLift(velocity: -1), now: 160)
        send(&flow, .flowTap(index: flow.top.sel), now: 161)
        let panel = if case .albumPanel = flow.top.screen { true } else { false }
        send(&flow, .menu, now: 162)
        send(&flow, .flowDrag(travel: 0), .flowDrag(travel: -0.5), .flowLift(velocity: 12), .menu, now: 170)  // a flick
        return panel
    }

    @Test func coverFlowRunsTheFingerPaths() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) coverFlowRunsTheFingerPaths") }

        #expect(Self.coverFlow())
    }

    /// The bytes of stack that `body` used on a thread of its own, from a stack of `size` bytes
    /// (1 MB unless given) filled with 0xA5 before it starts.
    static func highWater(size: Int = 1 << 20, _ body: @escaping () -> Void) -> Int {
        var raw: UnsafeMutableRawPointer?
        guard posix_memalign(&raw, 16_384, size) == 0, let base = raw else { return -1 }
        defer { free(base) }
        memset(base, 0xA5, size)
        var attr = pthread_attr_t()
        pthread_attr_init(&attr)
        defer { pthread_attr_destroy(&attr) }
        guard pthread_attr_setstack(&attr, base, size) == 0 else { return -1 }
        let arg = Unmanaged.passRetained(Work(body)).toOpaque()
        #if canImport(Darwin)
        var thread: pthread_t?
        guard pthread_create(&thread, &attr, { Work.run($0) }, arg) == 0, let thread else { return -1 }
        pthread_join(thread, nil)
        #else
        var thread = pthread_t()
        guard pthread_create(&thread, &attr, { Work.run($0) }, arg) == 0 else { return -1 }
        pthread_join(thread, nil)
        #endif
        let bytes = base.assumingMemoryBound(to: UInt8.self)
        var low = 0
        while low < size && bytes[low] == 0xA5 { low += 1 }
        return size - low
    }

    /// The work for the thread, passed through its one pointer argument.
    final class Work {
        let body: () -> Void
        init(_ body: @escaping () -> Void) { self.body = body }

        static func run(_ arg: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer? {
            guard let arg else { return nil }
            DeepRun.markInPlace()  // #1194: the script's `send` runs here, on the measured stack
            Unmanaged<Work>.fromOpaque(arg).takeRetainedValue().body()
            return nil
        }
    }

    /// Measured on main e94c615 (CLA-350): 440 KB on macOS 15 CI (Xcode), 438 KB on Linux CI
    /// (swift:6.0). Swift 6.2.4 on x86_64 Linux measured 608 KB: a newer compiler can need more.
    /// After the `ReducerRun` struct (#936): 329 KB on macOS CI, 261 KB on Linux CI.
    @Test func reduceUsesLessStackThanATestThreadHas() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) reduceUsesLessStackThanATestThreadHas") }

        let used = Self.highWater { Self.script() }
        print("CLA-350 reduce stack high-water: \(used / 1024) KB (\(used) bytes)")
        #expect(used > 0)
        // A macOS test thread has 512 KB, where the reducer crashed. The limit is 400 KB: the
        // measured 329 KB with room, so a growth that would crash shows here first. A Linux
        // test thread has more, and the number there changes with the toolchain (608-619 KB on
        // Swift 6.2.4 x86_64), so Linux prints it only.
        #if canImport(Darwin)
        #expect(used < 400 * 1024, "reduce used \(used / 1024) KB of stack (limit 400 KB); a macOS test thread has 512 KB")
        #endif
    }

    /// CLA-392: the simulator walk (Debug) crashed with a stack overflow in `Store.prepare`, on a
    /// 512 KB cooperative thread: tracksRefreshed of Liked Songs with Albums open runs
    /// applyRefresh -> keepSelection -> rows(for:) -> tracks(in:). The thread the prepared reduce
    /// runs on must have at least twice the stack this path uses (measured on an owned 8 MB stack).
    @MainActor @Test func thePreparedReduceHasRoomOnItsThread() async {
        var s = withCoverFlow(tenAlbums)
        s.stack.append(Frame(screen: .albums))
        s.refreshing.insert(Playlist.likedSongsID)
        let liked = s.library[0].tracks
        let action = Action.tracksRefreshed(playlist: Playlist.likedSongsID, tracks: liked.reversed() + [
            Track(id: "t-new", title: "New", artist: "a", duration: 100, album: Album(id: "spotify:album:new", name: "New")),
        ])
        let env = Dependencies(now: { 100 }, random: { _ in 0 })
        let used = Self.preparedPath(s, action, env)
        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: s, env: env, platform: .phone)
        let (prepared, _) = await store.prepare(action)
        print("CLA-392 prepared path stack high-water: \(used / 1024) KB; prepare thread stack: \(prepared.stack / 1024) KB")
        #expect(used > 0)
        #expect(!prepared.onMain)
        // On Linux the thread's size is Foundation's number, not read from the thread (see
        // `Prepared.threadStack`), so Linux prints it only, as `reduceUsesLessStackThanATestThreadHas`.
        #if canImport(Darwin)
        #expect(prepared.stack >= 2 * used, "the prepared reduce runs on \(prepared.stack / 1024) KB; its path uses \(used / 1024) KB")
        #endif
    }

    /// The stack the prepared path uses: the reduce and `warmLists`, as `Store.prepare` runs them.
    static func preparedPath(_ s: AppState, _ action: Action, _ env: Dependencies) -> Int {
        highWater(size: 8 << 20) {
            var copy = s
            _ = reduce(&copy, action, env)
            copy.warmLists()
        }
    }

    /// The size of one `AppState` value. Each copy of it on the stack (a parameter, a local, a
    /// temporary) costs this much in a debug frame, so a bigger state brings the reducer nearer
    /// the stack limit (CLA-306, #923).
    static let stateLimit = 4 * 1024  // measured 2,680 bytes on main e94c615 (CLA-350), macOS and Linux

    @Test func appStateStaysSmall() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) appStateStaysSmall") }

        let size = MemoryLayout<AppState>.size, stride = MemoryLayout<AppState>.stride
        print("CLA-350 AppState size: \(size) bytes, stride \(stride) bytes")
        #expect(stride < Self.stateLimit, "AppState is \(stride) bytes: move new parts to a `Heap` box, see CLA-350")
    }

    /// The time of 10,000 ticks on Now Playing, printed to compare before and after the split.
    /// No limit: a time depends on the machine.
    @Test func tenThousandTicks() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) tenThousandTicks") }

        var s = playing()
        let e = Dependencies(now: { 100 }, random: { _ in 0 })
        let clock = ContinuousClock()
        let time = clock.measure {
            for _ in 0..<10_000 { _ = reduce(&s, .tick, e) }
        }
        print("CLA-350 10,000 ticks: \(time)")
        #expect(s.current != nil)
    }
}
