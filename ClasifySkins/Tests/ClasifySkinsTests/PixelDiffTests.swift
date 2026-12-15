import Testing

/// `PixelDiff` gives exactly what the old expressions gave, at every call site's own operator.
@Suite struct PixelDiffTests {
    // The old expressions, as they were at the call sites.
    static func oldReduce(_ a: [UInt8], _ b: [UInt8]) -> Int { zip(a, b).reduce(0) { max($0, abs(Int($1.0) - Int($1.1))) } }
    static func oldMapMax(_ a: [UInt8], _ b: [UInt8]) -> Int { zip(a, b).map { abs(Int($0) - Int($1)) }.max() ?? 0 }
    static func oldOver(_ a: [UInt8], _ b: [UInt8], _ limit: Int) -> Int { zip(a, b).filter { abs(Int($0) - Int($1)) > limit }.count }
    /// K3DColorTurnTests.worst before: an unsafe-buffer loop over `min(a.count, b.count)`.
    static func oldLoop(_ a: [UInt8], _ b: [UInt8]) -> Int {
        var worst = 0
        for i in 0..<min(a.count, b.count) {
            let d = Int(a[i]) - Int(b[i])
            if d > worst { worst = d } else if -d > worst { worst = -d }
        }
        return worst
    }

    /// A fixed pseudo-random byte list, the same on every run.
    static func bytes(_ count: Int, seed: UInt64) -> [UInt8] {
        var x = seed
        return (0..<count).map { _ in
            x = x &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return UInt8(truncatingIfNeeded: x >> 56)
        }
    }

    static var pairs: [(String, [UInt8], [UInt8])] {
        let big = PixelDiff.chunk + 3  // over a chunk edge
        var firstHigh = [UInt8](repeating: 100, count: big), lastHigh = firstHigh
        firstHigh[0] = 255
        lastHigh[big - 1] = 0
        var edge = [UInt8](repeating: 0, count: big)
        edge[PixelDiff.chunk - 1] = 9
        edge[PixelDiff.chunk] = 8
        return [
            ("empty", [], []),
            ("empty and not", [], [1, 2, 3]),
            ("shorter a", [0, 0], [5, 255, 255]),
            ("shorter b", [10, 20, 30, 200], [12, 20]),
            ("equal", bytes(1000, seed: 1), bytes(1000, seed: 1)),
            ("0 and 255", [UInt8](repeating: 0, count: 5000), [UInt8](repeating: 255, count: 5000)),
            ("255 and 0", [UInt8](repeating: 255, count: 7), [UInt8](repeating: 0, count: 7)),
            ("random", bytes(100_001, seed: 7), bytes(100_001, seed: 8)),
            ("random, lengths differ", bytes(big, seed: 3), bytes(big - 9_000, seed: 4)),
            ("near random", bytes(big, seed: 5), bytes(big, seed: 5).enumerated().map { $0.element &+ UInt8($0.offset % 3) }),
            ("max at the first byte", firstHigh, [UInt8](repeating: 100, count: big)),
            ("max at the last byte", lastHigh, [UInt8](repeating: 100, count: big)),
            ("at a chunk edge", edge, [UInt8](repeating: 0, count: big)),
        ]
    }

    @Test func theHelperGivesTheOldResults() {
        for (name, a, b) in Self.pairs {
            let worst = PixelDiff.worst(a, b)
            #expect(worst == Self.oldReduce(a, b), "\(name): reduce")
            #expect(worst == Self.oldMapMax(a, b), "\(name): map max")
            #expect(worst == Self.oldLoop(a, b), "\(name): loop")
            #expect(PixelDiff.worst(b, a) == worst, "\(name): turned")
            for limit in [0, 1, 2, 6, 8, 9, 254, 255] {  // 8: K3DPartsTests' `> 8`
                #expect(PixelDiff.count(a, b, over: limit) == Self.oldOver(a, b, limit), "\(name): over \(limit)")
            }
        }
    }
}
