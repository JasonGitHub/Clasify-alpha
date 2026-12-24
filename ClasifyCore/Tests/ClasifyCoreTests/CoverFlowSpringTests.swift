import Testing
@testable import ClasifyCore

/// CLA-308 part 2: the glide's closed form (`CoverFlowSpring`). The match with SwiftUI's own
/// spring is checked on macOS in ClasifySkins (`CoverFlowSpringMatchTests`).
@Suite struct CoverFlowSpringTests {
    @Test func aSpringFromRestReachesItsTargetWithNoOvershoot() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSpringFromRestReachesItsTargetWithNoOvershoot") }

        let s = CoverFlowSpring(at: 0, target: 5, now: 10)
        #expect(s.pos(at: 10) == 0)
        #expect(s.pos(at: 9) == 0)  // never before its start
        var last = 0.0
        for i in 1...200 {
            let p = s.pos(at: 10 + Double(i) * 0.01)
            #expect(p >= last && p <= 5)
            last = p
        }
        #expect(s.rests(at: 11.5))
        #expect(!s.rests(at: 10.1))
    }

    /// A new target keeps the place and the speed of that moment (the built glide's retarget).
    @Test func aRetargetKeepsThePlaceAndTheSpeed() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aRetargetKeepsThePlaceAndTheSpeed") }

        var s = CoverFlowSpring(at: 0, target: 3, now: 0)
        let pos = s.pos(at: 0.1), speed = s.speed(at: 0.1)
        #expect(speed > 5)
        s.retarget(4, now: 0.1)
        #expect(abs(s.pos(at: 0.1) - pos) < 1e-12)
        #expect(abs(s.speed(at: 0.1) - speed) < 1e-12)
        #expect(s.target == 4)
        #expect(s.rests(at: 2))
        #expect(abs(s.pos(at: 2) - 4) < CoverFlowSpring.restGap)
    }

    /// The speed is the place's slope.
    @Test func theSpeedIsThePlacesSlope() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSpeedIsThePlacesSlope") }

        let s = CoverFlowSpring(at: 2, speed: -4, target: 7, now: 1)
        for t in stride(from: 1.0, through: 2.0, by: 0.05) {
            let slope = (s.pos(at: t + 1e-6) - s.pos(at: t - 1e-6)) / 2e-6
            #expect(abs(slope - s.speed(at: t)) < 1e-4 || t == 1)
        }
    }

    /// A hand-over moves the place and the target by the same amount, with the same speed.
    @Test func aShiftKeepsTheSpeed() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aShiftKeepsTheSpeed") }

        var s = CoverFlowSpring(at: 10, target: 14, now: 0)
        let pos = s.pos(at: 0.05), speed = s.speed(at: 0.05)
        s.shift(by: -8, now: 0.05)
        #expect(abs(s.pos(at: 0.05) - (pos - 8)) < 1e-12)
        #expect(abs(s.speed(at: 0.05) - speed) < 1e-12)
        #expect(s.target == 6)
    }
}
