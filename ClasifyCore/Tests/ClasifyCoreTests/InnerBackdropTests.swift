import Foundation
import Testing
@testable import ClasifyCore

/// #1170: the Duo inner display's background, Designer 2's recipe (`bg.py`). The numbers come
/// from a Python copy of this code; on the mock's covers that copy gives the mock's tints within
/// 0.003 (#32434c and #1d3b4c on two of them).
struct InnerBackdropTests {
    /// A cover of one color, or of two halves (left, right).
    func cover(_ left: [UInt8], _ right: [UInt8]? = nil, side: Int = 8) -> [UInt8] {
        var bytes: [UInt8] = []
        let second = right ?? left
        for _ in 0..<side {
            for x in 0..<side {
                bytes += x < side / 2 ? left : second
                bytes.append(255)
            }
        }
        return bytes
    }

    func close(_ a: InnerBackdrop.RGB, _ b: InnerBackdrop.RGB, _ what: String) {
        #expect(abs(a.r - b.r) < 1e-6 && abs(a.g - b.g) < 1e-6 && abs(a.b - b.b) < 1e-6, "\(what): \(a) vs \(b)")
    }

    @Test func theTintIsTheStrongestColorMadeDark() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theTintIsTheStrongestColorMadeDark") }

        close(InnerBackdrop.tint(rgba: cover([200, 60, 40]), width: 8, height: 8), .init(0.3, 0.13725, 0.114), "red")
        // Half blue, half grey: the blue wins; grey has no weight.
        close(InnerBackdrop.tint(rgba: cover([20, 40, 220], [120, 120, 120]), width: 8, height: 8), .init(0.114, 0.1326, 0.3), "blue")
        close(InnerBackdrop.tint(rgba: cover([90, 90, 90]), width: 8, height: 8), .init(0.3, 0.3, 0.3), "grey")
        // A dark, dull cover keeps only a trace of its color (saturation x 0.12).
        close(InnerBackdrop.tint(rgba: cover([30, 28, 26]), width: 8, height: 8), .init(0.3, 0.2976, 0.2952), "dark")
    }

    @Test func thePictureIsDarkTintedAndLighterAtTheTop() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePictureIsDarkTintedAndLighterAtTheTop") }

        let p = InnerBackdrop.make(rgba: cover([200, 60, 40]), width: 8, height: 8)
        #expect(p.width == 119 && p.height == 84 && p.rgba.count == 119 * 84 * 4)
        func px(_ x: Int, _ y: Int) -> [Double] { (0..<3).map { Double(p.rgba[(y * 119 + x) * 4 + $0]) } }
        // The fine noise adds 0 ..< 1 before the bytes are cut, so each part is within 1.
        let points: [(Int, Int, [Double])] = [(0, 0, [126.70, 43.82, 31.97]), (0, 83, [84.47, 29.21, 21.32]), (60, 41, [105.84, 36.60, 26.71])]
        for (x, y, want) in points {
            let got = px(x, y)
            for c in 0..<3 {
                let low: Double = want[c].rounded(.down), high: Double = want[c] + 1
                #expect(got[c] >= low && got[c] <= high, "\(x),\(y) part \(c): \(got[c])")
            }
        }
        #expect((0..<p.rgba.count / 4).allSatisfy { p.rgba[$0 * 4 + 3] == 255 })
    }

    @Test func theSameCoverGivesTheSamePicture() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSameCoverGivesTheSamePicture") }

        let a = InnerBackdrop.make(rgba: cover([20, 40, 220], [120, 120, 120]), width: 8, height: 8)
        #expect(a == InnerBackdrop.make(rgba: cover([20, 40, 220], [120, 120, 120]), width: 8, height: 8))
        #expect(a != InnerBackdrop.make(rgba: cover([20, 40, 220], [120, 120, 120]), width: 8, height: 8, seed: 2))
    }

    @Test func badBytesGiveAGreyTintNotACrash() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) badBytesGiveAGreyTintNotACrash") }

        close(InnerBackdrop.tint(rgba: [1, 2, 3], width: 8, height: 8), .init(0.3, 0.3, 0.3), "short")
        #expect(InnerBackdrop.make(rgba: [], width: 0, height: 0).rgba.count == 119 * 84 * 4)
    }

    @Test func theBlurKeepsAFlatColorAndSpreadsAnEdge() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theBlurKeepsAFlatColorAndSpreadsAnEdge") }

        let flat = InnerBackdrop.boxBlur([Double](repeating: 7, count: 30), 6, 5, 2)
        #expect(flat.allSatisfy { abs($0 - 7) < 1e-9 })
        var step = [Double](repeating: 0, count: 10); for i in 5..<10 { step[i] = 10 }
        let soft = InnerBackdrop.boxBlur(step, 10, 1, 1)
        #expect(soft[4] > 0 && soft[4] < 10 && soft[0] == 0 && soft[9] == 10)
    }

    @Test func hsvMatchesPython() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) hsvMatchesPython") }

        let (h, s, v) = InnerBackdrop.hsv(.init(0.2, 0.4, 0.8))
        #expect(abs(h - 0.6111111) < 1e-6 && abs(s - 0.75) < 1e-9 && abs(v - 0.8) < 1e-9)
        let c = InnerBackdrop.rgb(h: 0.6111111111, s: 0.75, v: 0.8)
        #expect(abs(c.r - 0.2) < 1e-6 && abs(c.g - 0.4) < 1e-6 && abs(c.b - 0.8) < 1e-6)
    }
}
