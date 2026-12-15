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

    static let watchdog: Void = {
        let thread = Thread {
            while true {
                Thread.sleep(forTimeInterval: 2)
                let asked = Date()
                let main = DispatchSemaphore(value: 0), pool = DispatchSemaphore(value: 0)
                DispatchQueue.main.async { main.signal() }
                Task.detached { pool.signal() }
                pool.wait()
                log(String(format: "probe pool %.0f", Date().timeIntervalSince(asked) * 1000))
                let outAsked = Date()
                FileHandle.standardOutput.write(Data("probe-out\n".utf8))
                log(String(format: "probe stdout %.0f", Date().timeIntervalSince(outAsked) * 1000))
                while main.wait(timeout: .now() + 2) == .timedOut {
                    let names = state.withLock { s in s.inflight.sorted { $0.value < $1.value }.map(\.key) }
                    log(String(format: "probe main waiting %.0f; inflight %d: %@", Date().timeIntervalSince(asked) * 1000,
                               names.count, names.prefix(12).joined(separator: ", ")))
                }
                log(String(format: "probe main %.0f", Date().timeIntervalSince(asked) * 1000))
            }
        }
        thread.start()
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
