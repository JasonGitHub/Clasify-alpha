/// A CSS `cubic-bezier(x1, y1, x2, y2)`, for the moves whose place is worked out from the time.
struct CubicBezier {
    let x1, y1, x2, y2: Double

    init(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) {
        (self.x1, self.y1, self.x2, self.y2) = (x1, y1, x2, y2)
    }

    /// The curve's y at `x`, from 0 to 1: finds the curve point with that x by bisection, in
    /// `halvings` steps. Each caller keeps its own number of steps, so its values stay the same to the last bit.
    func y(at x: Double, halvings: Int = 32) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        func curve(_ s: Double, _ a: Double, _ b: Double) -> Double {
            3 * (1 - s) * (1 - s) * s * a + 3 * (1 - s) * s * s * b + s * s * s
        }
        var low = 0.0, high = 1.0
        for _ in 0..<halvings {
            let mid = (low + high) / 2
            if curve(mid, x1, x2) < x { low = mid } else { high = mid }
        }
        return curve((low + high) / 2, y1, y2)
    }
}
