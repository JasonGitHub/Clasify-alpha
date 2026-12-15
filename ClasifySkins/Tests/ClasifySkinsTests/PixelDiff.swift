import Accelerate

/// Whole-frame byte compares for the tests, on Accelerate's vDSP. The tests build without
/// optimization, and a plain Swift loop over a frame's millions of bytes there took most of the
/// Skins test run (Skins test time study, 12-16: ~75 % of the main thread's samples). vDSP is
/// optimized library code, so the build mode does not slow it.
///
/// The results are exact, the same integers as the old expressions: a byte becomes a Float
/// exactly, a difference of two bytes is a whole number from -255 to 255, and a chunk's count
/// is at most `chunk`, far under 2^24. Like `zip`, both functions compare only the first
/// `min(a.count, b.count)` bytes.
enum PixelDiff {
    /// Bytes per vDSP pass: small buffers, the same for every frame size.
    static let chunk = 1 << 16

    /// The largest `abs(Int(a[i]) - Int(b[i]))`, 0 when nothing is compared. The same as
    /// `zip(a, b).reduce(0) { max($0, abs(Int($1.0) - Int($1.1))) }`.
    static func worst(_ a: [UInt8], _ b: [UInt8]) -> Int {
        var worst: Float = 0
        passes(a, b) { difference, n in
            var m: Float = 0
            vDSP_maxmgv(difference, 1, &m, n)
            worst = max(worst, m)
        }
        return Int(worst)
    }

    /// How many `i` have `abs(Int(a[i]) - Int(b[i])) > limit`. The same as
    /// `zip(a, b).filter { abs(Int($0) - Int($1)) > limit }.count`.
    static func count(_ a: [UInt8], _ b: [UInt8], over limit: Int) -> Int {
        var count = 0
        var signs = [Float](repeating: 0, count: chunk)
        passes(a, b) { difference, n in
            // |d| > limit, for whole numbers, is |d| >= limit + 0.5. vDSP_vlim gives +1 there, else -1.
            var threshold = Float(limit) + 0.5, one: Float = 1, sum: Float = 0
            vDSP_vabs(difference, 1, difference, 1, n)
            vDSP_vlim(difference, 1, &threshold, &one, &signs, 1, n)
            vDSP_sve(signs, 1, &sum, n)
            count += (Int(sum) + Int(n)) / 2
        }
        return count
    }

    /// Calls `body` with `a - b` as Floats, one chunk at a time.
    private static func passes(_ a: [UInt8], _ b: [UInt8], _ body: (UnsafeMutablePointer<Float>, vDSP_Length) -> Void) {
        let total = min(a.count, b.count)
        guard total > 0 else { return }
        var fa = [Float](repeating: 0, count: chunk), fb = fa, difference = fa
        a.withUnsafeBufferPointer { a in
            b.withUnsafeBufferPointer { b in
                fa.withUnsafeMutableBufferPointer { fa in
                    fb.withUnsafeMutableBufferPointer { fb in
                        difference.withUnsafeMutableBufferPointer { difference in
                            var start = 0
                            while start < total {
                                let n = vDSP_Length(min(chunk, total - start))
                                vDSP_vfltu8(a.baseAddress! + start, 1, fa.baseAddress!, 1, n)
                                vDSP_vfltu8(b.baseAddress! + start, 1, fb.baseAddress!, 1, n)
                                vDSP_vsub(fb.baseAddress!, 1, fa.baseAddress!, 1, difference.baseAddress!, 1, n)  // a - b
                                body(difference.baseAddress!, n)
                                start += Int(n)
                            }
                        }
                    }
                }
            }
        }
    }
}
