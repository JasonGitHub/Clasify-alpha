import Foundation
import Synchronization
import Testing

// MEASUREMENT ONLY (Skins test time study, not for merge). Writes to stderr, which is not
// buffered: each line has the seconds since the first test started.
//   timing start|end <test>  : when the test scope begins and ends
//   probe main <ms>          : how long the main queue took to run a block (asked every 2 s)
//   probe pool <ms>          : how long a detached task took to start (asked every 2 s)
//   probe stdout <ms>        : how long a short write to stdout took
//   inflight <n> <names>     : tests started and not ended, when the main probe is over 2 s
enum TestTiming {
    static let state = Mutex<(start: Date?, inflight: [String: Date])>((nil, [:]))

    static func now() -> Double {
        let start = state.withLock { s -> Date in
            if let d = s.start { return d }
            let d = Date()
            s.start = d
            return d
        }
        return Date().timeIntervalSince(start)
    }

    static func log(_ line: String) {
        FileHandle.standardError.write(Data(String(format: "[t %8.3f] %@\n", now(), line).utf8))
    }

    /// Three probe threads, so one stalled probe cannot hide or stretch another (Codex on #928).
    /// Each answer time is taken inside its callback.
    static func every(_ body: @escaping @Sendable () -> Void) {
        Thread {
            while true {
                Thread.sleep(forTimeInterval: 2)
                body()
            }
        }.start()
    }

    static func inflight() -> String {
        let names = state.withLock { s in s.inflight.sorted { $0.value < $1.value }.map(\.key) }
        return "inflight \(names.count): " + names.prefix(12).joined(separator: ", ")
    }

    /// While the main queue does not answer, `/usr/bin/sample` takes the process's stacks for
    /// 3 s, at most 4 times, 60 s apart. The text goes to SNAPSHOT_DIR (the run's picture pack).
    static let samples = Mutex<(count: Int, last: Date?)>((0, nil))

    static func sampleIfDue(_ waited: Double) {
        guard waited > 10, let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let n: Int? = samples.withLock { s in
            guard s.count < 4, s.last.map({ Date().timeIntervalSince($0) > 60 }) ?? true else { return nil }
            s.count += 1
            s.last = Date()
            return s.count
        }
        guard let n else { return }
        let out = "\(dir)/timing-sample-\(n).txt"
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/sample")
        task.arguments = [String(ProcessInfo.processInfo.processIdentifier), "3", "-file", out]
        do {
            try task.run()
            task.waitUntilExit()
            log("sample \(n) written: \(out) (exit \(task.terminationStatus))")
        } catch {
            log("sample \(n) failed: \(error)")
        }
    }

    static let watchdog: Void = {
        every {
            let asked = Date(), answered = Answer(), done = DispatchSemaphore(value: 0)
            DispatchQueue.main.async { answered.time.withLock { $0 = Date() }; done.signal() }
            while done.wait(timeout: .now() + 2) == .timedOut {
                let waited = Date().timeIntervalSince(asked)
                log(String(format: "probe main waiting %.0f; %@", waited * 1000, inflight()))
                sampleIfDue(waited)
            }
            let at = answered.time.withLock { $0 } ?? Date()
            log(String(format: "probe main %.0f", at.timeIntervalSince(asked) * 1000))
        }
        every {
            let asked = Date(), answered = Answer(), done = DispatchSemaphore(value: 0)
            Task.detached { answered.time.withLock { $0 = Date() }; done.signal() }
            while done.wait(timeout: .now() + 2) == .timedOut {
                log(String(format: "probe pool waiting %.0f; %@", Date().timeIntervalSince(asked) * 1000, inflight()))
            }
            let at = answered.time.withLock { $0 } ?? Date()
            log(String(format: "probe pool %.0f", at.timeIntervalSince(asked) * 1000))
        }
        every {
            let asked = Date()
            FileHandle.standardOutput.write(Data("probe-out\n".utf8))
            log(String(format: "probe stdout %.0f", Date().timeIntervalSince(asked) * 1000))
        }
    }()
}

struct TimedTrait: SuiteTrait, TestTrait, TestScoping {
    var isRecursive: Bool { true }

    func scopeProvider(for test: Test, testCase: Test.Case?) -> Self? {
        testCase == nil ? nil : self  // per test case only, not around whole suites
    }

    func provideScope(for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void) async throws {
        TestTiming.watchdog
        let name = test.id.description
        let key = "\(name)#\(UUID().uuidString.prefix(4))"
        TestTiming.state.withLock { $0.inflight[key] = Date() }
        TestTiming.log("timing start \(name)")
        defer {
            TestTiming.state.withLock { _ = $0.inflight.removeValue(forKey: key) }
            TestTiming.log("timing end \(name)")
        }
        try await function()
    }
}

extension Trait where Self == TimedTrait {
    static var timed: Self { TimedTrait() }
}

/// The time a probe's callback ran. A class, so escaping callbacks can share the lock.
final class Answer: Sendable {
    let time = Mutex<Date?>(nil)
}
