import Foundation
import Testing

/// TEMP diagnostic (set #1314 Core failure), never merged: every 0.5 s, the CPU of each thread
/// of this process from /proc, printed at the end.
@Suite struct ProcSamplerDiag {
    static func threads() -> [Int: (String, Double)] {
        var out: [Int: (String, Double)] = [:]
        let dir = "/proc/self/task"
        guard let tids = try? FileManager.default.contentsOfDirectory(atPath: dir) else { return out }
        for tid in tids {
            guard let stat = try? String(contentsOfFile: "\(dir)/\(tid)/stat", encoding: .utf8),
                let open = stat.firstIndex(of: "("), let close = stat.lastIndex(of: ")") else { continue }
            let name = String(stat[stat.index(after: open)..<close])
            let rest = stat[stat.index(close, offsetBy: 2)...].split(separator: " ")
            guard rest.count > 13, let u = Double(rest[11]), let s = Double(rest[12]) else { continue }
            out[Int(tid) ?? 0] = (name, (u + s) / 100)
        }
        return out
    }

    @Test func sampleTheThreads() async {
        let pid = Int(ProcessInfo.processInfo.processIdentifier)
        let done = Mutex2()
        let thread = Thread {
            var last = Self.threads(), lines: [String] = []
            let start = Date()
            while Date().timeIntervalSince(start) < 32 {
                Thread.sleep(forTimeInterval: 0.5)
                let now = Self.threads()
                var busy: [String] = []
                var total = 0.0
                for (tid, v) in now {
                    let d = v.1 - (last[tid]?.1 ?? 0)
                    total += d
                    if d >= 0.1 { busy.append("\(tid == pid ? "MAIN" : v.0)/\(tid) \(String(format: "%.2f", d))") }
                }
                let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"; f.timeZone = TimeZone(identifier: "UTC")
                lines.append("PROC-DIAG \(f.string(from: Date())) threads \(now.count) cpu \(String(format: "%.2f", total)) s/0.5 s: \(busy.sorted().joined(separator: ", "))")
                last = now
            }
            print(lines.joined(separator: "\n"))
            done.set()
        }
        thread.start()
        while !done.get() { try? await Task.sleep(for: .milliseconds(200)) }
    }
}

final class Mutex2: @unchecked Sendable {  // TEMP diagnostic only: guarded by its NSLock
    private let lock = NSLock()
    private var value = false
    func set() { lock.lock(); value = true; lock.unlock() }
    func get() -> Bool { lock.lock(); defer { lock.unlock() }; return value }
}
