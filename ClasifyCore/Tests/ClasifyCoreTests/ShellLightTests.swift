import Foundation
import Testing
@testable import ClasifyCore

/// CLA-408: the metal shells' light against the numbers of Designer 2's body-build-spec.md.
@Suite struct ShellLightTests {
    /// The Pro Max.
    static func proMax(_ metal: ShellMetal) -> ShellLight {
        ShellLight(metal, width: 1320, height: 2868, scale: 3, corners: ScreenCorners(62))
    }

    /// Far from every edge, Silver is the table by v, smoothed. Between the stops the table is
    /// straight, so there the smoothing changes nothing.
    @Test func silversMiddleFollowsTheTable() {
        let light = Self.proMax(.silver)
        for (v, tone) in [(0.15, 210.0), (0.40, 226), (0.62, 228.3), (0.74, 207), (0.86, 178)] {
            #expect(abs(light.tone(660, Int(v * 2868)) - tone) < 1.6, "v \(v)")
        }
        // The light leans: the right side is .16 of the height ahead of the left.
        #expect(abs(light.tone(330, Int(0.44 * 2868)) - light.tone(990, Int(0.36 * 2868))) < 0.5)
    }

    @Test func silversEdgeIsDarkAndNeverUnder60() {
        let light = Self.proMax(.silver)
        let y = Int(0.40 * 2868)
        for points in [2.0, 8.67, 20, 40, 76.7] {
            let x = Int(points * 3), d = (Double(x) + 0.5) / 3, t = min(d / 76.7, 1), s = t * t * (3 - 2 * t)
            let v = (Double(y) + 0.5) / 2868 + 0.16 * ((Double(x) + 0.5) / 1320 - 0.5)
            let expected = 214 + 24 * (v - 0.25) / 0.30 - 42 * pow(1 - s, 1.6) - 88 * exp(-d / 8.67)
            #expect(abs(light.tone(x, y) - expected) < 1, "\(points) points in")
        }
        #expect(light.tone(660, 2867) == 60)
        #expect(light.tone(0, 2867) == 60)
    }

    @Test func graphiteFollowsItsTables() {
        let light = Self.proMax(.graphite)
        func dark(_ tone: Double) -> Double {
            tone < 118 ? 12 + (tone - 88) * 12 / 30 : tone < 175 ? 24 + (tone - 118) * 16 / 57
                : tone < 210 ? 40 + (tone - 175) * 18 / 35 : 58 + (tone - 210) * 22 / 28
        }
        // The middle: half left, half right.
        for (part, both) in [(0.25, 214.0), (0.50, 233), (0.65, 218), (0.80, 189.5), (0.90, 140)] {
            #expect(abs(light.tone(660, Int(part * 2868)) - dark(both)) < 0.5, "\(part)")
        }
        // The left edge at half height (tone 235), mixed toward 88.
        for (points, amount) in [(3.0, 0.80), (9, 0.47), (18, 0.22), (30, 0.04), (36, 0)] {
            #expect(abs(light.tone(Int(points * 3), 1434) - dark(235 + (88 - 235) * amount)) < 1.2, "\(points) points in")
        }
        #expect(light.tone(660, 0) >= 12 && light.tone(660, 0) < 15)
    }

    /// The dark edge follows the round corner; an SE's is square; the Duo's left is nearly square.
    @Test func theEdgeFollowsTheCorner() {
        for metal in ShellMetal.allCases {
            let round = Self.proMax(metal)
            // On the corner's arc, 45 degrees: 62 x (1 - .7071) = 18.2 points from both edges.
            #expect(abs(round.tone(55, 55) - round.tone(0, 300)) < 4, "\(metal)")
            let se = ShellLight(metal, width: 750, height: 1334, scale: 2, corners: .of(width: 375, height: 667, scale: 2))
            #expect(se.tone(36, 36) > round.tone(55, 55) + 10, "\(metal)")
            let duo = ShellLight(metal, width: 1398, height: 2034, scale: 3, corners: .of(width: 466, height: 678, scale: 3))
            #expect(duo.tone(52, 52) > duo.tone(1397 - 52, 52) + 10, "\(metal)")
        }
    }

    /// Designer 2's rule for square corners (square-corner.py): no diagonal line on an SE or on the
    /// Duo's left. Across the diagonal the tone bends no more than next to it. The old rule, the
    /// nearest edge, has a crease there.
    @Test func aSquareCornerHasNoDiagonalLine() {
        for metal in ShellMetal.allCases {
            for (light, step) in [(ShellLight(metal, width: 750, height: 1334, scale: 2, corners: ScreenCorners(0)), 4),
                                  (ShellLight(metal, width: 1398, height: 2034, scale: 3, corners: ScreenCorners(left: 0, right: 59)), 6)] {
                for at in [10, 20, 30].map({ $0 * step / 2 }) {
                    func bend(_ x: Int) -> Double { abs(light.tone(x - step, at) - 2 * light.tone(x, at) + light.tone(x + step, at)) }
                    #expect(bend(at) < max(bend(at - step), bend(at + step)) + 0.5, "\(metal) \(at)")
                }
            }
        }
    }

    /// Away from the corners the square rule is the old one: the distance to the nearest edge.
    @Test func aSquarePhonesEdgesStay() {
        for metal in ShellMetal.allCases {
            let square = ShellLight(metal, width: 750, height: 1334, scale: 2, corners: ScreenCorners(0))
            let nearest = ShellLight(metal, width: 750, height: 1334, scale: 2, corners: ScreenCorners(0.01))
            for x in [0, 4, 16, 40, 80, 375, 749] { #expect(abs(square.tone(x, 667) - nearest.tone(x, 667)) < 1, "\(metal) x \(x)") }
            for y in [0, 4, 16, 40, 1330] { #expect(abs(square.tone(375, y) - nearest.tone(375, y)) < 1, "\(metal) y \(y)") }
        }
    }

    /// The Duo's two halves have two rules: no step where they meet, on any row.
    @Test func theDuosHalvesMeetWithNoStep() {
        for metal in ShellMetal.allCases {
            let duo = ShellLight(metal, width: 1398, height: 2034, scale: 3, corners: ScreenCorners(left: 0, right: 59))
            let steps = stride(from: 0, to: 2034, by: 3).map { abs(duo.tone(699, $0) - duo.tone(698, $0)) }
            #expect(steps.max()! < 1, "\(metal): \(steps.max()!)")
        }
    }

    @Test func eachPhonesCorners() {
        func corner(_ w: Double, _ h: Double, _ scale: Double = 3) -> ScreenCorners { .of(width: w, height: h, scale: scale) }
        #expect(corner(375, 667, 2) == ScreenCorners(0) && corner(414, 736) == ScreenCorners(0))
        #expect(corner(375, 812) == ScreenCorners(44))
        #expect(corner(414, 896, 2) == ScreenCorners(41.5) && corner(414, 896) == ScreenCorners(39))
        #expect(corner(390, 844) == ScreenCorners(47.33) && corner(428, 926) == ScreenCorners(53.33))
        #expect(corner(393, 852) == ScreenCorners(55) && corner(430, 932) == ScreenCorners(55))
        for (w, h) in [(402.0, 874.0), (420, 912), (440, 956)] { #expect(corner(w, h) == ScreenCorners(62)) }
        #expect(corner(466, 678) == ScreenCorners(left: 0, right: 59))
        #expect(corner(500, 1100) == .unknown)
    }

    /// The picture is the tones with at most one level of grain, grey and opaque, and no level
    /// runs long enough to show as a band (without the grain: over 100 rows).
    @Test func thePictureIsTheTonesWithAFineGrain() {
        for metal in ShellMetal.allCases {
            let light = ShellLight(metal, width: 402, height: 874, scale: 1, corners: ScreenCorners(62))
            let data = light.pixels()
            #expect(data.count == 402 * 874 * 4)
            func level(_ x: Int, _ y: Int) -> UInt8 { data[(y * 402 + x) * 4] }
            var sum = 0.0, longest = 0, run = 0
            for y in 0..<874 {
                let i = (y * 402 + 201) * 4, off = Double(data[i]) - light.tone(201, y)
                #expect(data[i] == data[i + 1] && data[i] == data[i + 2] && data[i + 3] == 255)
                #expect(abs(off) <= 1)
                sum += off
                run = y > 0 && level(201, y) == level(201, y - 1) ? run + 1 : 1
                longest = max(longest, run)
            }
            #expect(abs(sum / 874) < 0.1, "the grain does not lift the tone")
            #expect(longest < 30, "\(metal): \(longest)")
        }
    }

    @Test func onlyTheShownShellStays() {
        var keep = ShellKeep()
        #expect(keep.step(used: nil, choosing: false) == .init(), "the black shell draws nothing")
        #expect(keep.step(used: nil, choosing: true) == .init(draw: [.graphite, .silver]))
        #expect(keep.step(used: nil, choosing: true) == .init())
        #expect(keep.memoryWarning() == .init(drop: [.graphite, .silver]))
        #expect(keep.step(used: .silver, choosing: true) == .init(draw: [.silver]), "both are there: a drawn one costs nothing")
        #expect(keep.memoryWarning() == .init(drop: [.graphite]))
        #expect(keep.step(used: .silver, choosing: true) == .init(), "a warning's drop does not come back at the next beat")
        #expect(keep.step(used: .silver, choosing: false) == .init(draw: [.silver], drop: [.graphite]))
        #expect(keep.step(used: nil, choosing: false) == .init(drop: [.graphite, .silver]))
    }

    @Test func bothShellsAreWantedInSettings() {
        var s = AppState()
        s.stack = [Frame(screen: .main)]
        #expect(!s.shellsWanted)
        s.stack.append(Frame(screen: .settings))
        #expect(s.shellsWanted)
    }
}
