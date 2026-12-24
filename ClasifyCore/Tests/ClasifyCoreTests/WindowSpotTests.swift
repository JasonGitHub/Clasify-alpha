import Testing
@testable import ClasifyCore

/// The device window's spot (`WindowSpot.at`): a bad screen reading gives nil, never a trap.
@Suite struct WindowSpotTests {
    func spot(x: Double, y: Double, minX: Double = 0, maxY: Double = 982, width: Double = 1512, height: Double = 982) -> WindowSpot? {
        WindowSpot.at(x: x, y: y, screenMinX: minX, screenMaxY: maxY, width: width, height: height, mainScreen: true, screens: 1, display: 1)
    }

    @Test func centerOfTheScreenIsArea4() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) centerOfTheScreenIsArea4") }

        #expect(spot(x: 756, y: 491) == WindowSpot(area: 4, mainScreen: true, screens: 1, width: 1512, height: 982, display: 1))
    }

    @Test func cornersMapTopLeftToBottomRight() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) cornersMapTopLeftToBottomRight") }

        #expect(spot(x: 10, y: 970)?.area == 0)    // AppKit y goes up: high y is the top
        #expect(spot(x: 1500, y: 970)?.area == 2)
        #expect(spot(x: 10, y: 10)?.area == 6)
        #expect(spot(x: 1500, y: 10)?.area == 8)
    }

    @Test func aScreenLeftOfTheMainOneUsesItsOwnOrigin() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aScreenLeftOfTheMainOneUsesItsOwnOrigin") }

        #expect(spot(x: -1000, y: 500, minX: -1920, maxY: 1080, width: 1920, height: 1080)?.area == 4)
    }

    @Test func aCenterOffTheScreenIsClampedToTheEdgeArea() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aCenterOffTheScreenIsClampedToTheEdgeArea") }

        #expect(spot(x: -5000, y: 5000)?.area == 0)
        #expect(spot(x: 1e300, y: -1e300)?.area == 8)
    }

    @Test func zeroSizeScreenGivesNoSpot() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) zeroSizeScreenGivesNoSpot") }

        #expect(spot(x: 0, y: 0, width: 0) == nil)
        #expect(spot(x: 0, y: 0, height: 0) == nil)
        #expect(spot(x: 0, y: 0, width: 0, height: 0) == nil)
        #expect(spot(x: 0, y: 0, width: -1512) == nil)
    }

    @Test func nonFiniteValuesGiveNoSpot() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) nonFiniteValuesGiveNoSpot") }

        #expect(spot(x: .nan, y: 491) == nil)
        #expect(spot(x: 756, y: .infinity) == nil)
        #expect(spot(x: 756, y: 491, minX: -.infinity) == nil)
        #expect(spot(x: 756, y: 491, maxY: .nan) == nil)
        #expect(spot(x: 756, y: 491, width: .infinity) == nil)
        #expect(spot(x: 756, y: 491, height: .nan) == nil)
    }

    @Test func anImpossiblySizedScreenGivesNoSpot() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anImpossiblySizedScreenGivesNoSpot") }

        #expect(spot(x: 0, y: 0, width: 1e300) == nil)
        #expect(spot(x: 0, y: 0, height: 200_000) == nil)
    }
}
