import Foundation
import Testing

@testable import ClasifyCore

/// #1247: the album screen's background eases to the blend by the strip's place.
@Suite struct InnerBackdropEaseTests {
    typealias Ease = InnerBackdropEase
    static func all(_: String) -> Bool { true }
    static func none(_: String) -> Bool { false }

    func sum(_ w: [String: Double]) -> Double { w.values.reduce(0, +) }

    @Test func theTargetIsTheBlendByPlace() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theTargetIsTheBlendByPlace") }

        let t = Ease.target(album: "a", next: "b", share: 0.25, ready: Self.all, noCover: Self.none, last: [:])
        #expect(t == ["a": 0.75, "b": 0.25])
        // On an album: only that album.
        #expect(Ease.target(album: "a", next: "b", share: 0, ready: Self.all, noCover: Self.none, last: [:]) == ["a": 1])
    }

    @Test func aPictureNotReadyKeepsTheLastReadyBlend() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPictureNotReadyKeepsTheLastReadyBlend") }

        let last = ["a": 0.6, "b": 0.4]
        let t = Ease.target(album: "b", next: "c", share: 0.3, ready: { $0 != "c" }, noCover: Self.none, last: last)
        #expect(t == last)
        // A part that does not show (share 0) needs no picture.
        #expect(Ease.target(album: "b", next: "c", share: 0, ready: { $0 != "c" }, noCover: Self.none, last: last) == ["b": 1])
    }

    @Test func theDarkOnlyForNoCoverOrBeforeAnyPicture() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theDarkOnlyForNoCoverOrBeforeAnyPicture") }

        // First opening, nothing ready: the dark.
        #expect(Ease.target(album: "a", next: "b", share: 0, ready: Self.none, noCover: Self.none, last: [:]) == [Ease.dark: 1])
        // An album with no cover blends with the dark.
        let t = Ease.target(album: "a", next: "b", share: 0.5, ready: Self.all, noCover: { $0 == "b" }, last: [:])
        #expect(t == ["a": 0.5, Ease.dark: 0.5])
    }

    @Test func theFirstAimShowsAtOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFirstAimShowsAtOnce") }

        var e = Ease()
        #expect(e.isEmpty)
        e.aim(["a": 1], at: 10)
        for t in [10.0, 10.01, 10.1] {
            let w = e.weights(at: t)
            #expect(w.count == 1 && abs((w["a"] ?? 0) - 1) < 1e-9)
        }
    }

    @Test func itEasesInAboutAQuarterSecondAndNeverInOneFrame() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) itEasesInAboutAQuarterSecondAndNeverInOneFrame") }

        var e = Ease()
        e.aim(["a": 1], at: 0)
        e.aim(["b": 1], at: 1)
        let frame = 1.0 / 60
        let one = e.weights(at: 1 + frame)["b"] ?? 0
        #expect(one > 0.1 && one < 0.3, "one frame moves \(one)")
        let quarter = e.weights(at: 1.25)["b"] ?? 0
        #expect(quarter > 0.93 && quarter < 0.97, "0.25 s moves \(quarter)")
        #expect(abs(sum(e.weights(at: 1.1)) - 1) < 1e-9)
        #expect(!e.settled(at: 1.25))
        #expect(e.settled(at: 1.4))
        #expect(e.weights(at: 1.4) == ["b": 1])
        #expect(abs(e.settleTime - (1 + Ease.tau * log(100))) < 1e-9)
    }

    @Test func aNewAimStartsFromWhatShowsWithNoJump() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aNewAimStartsFromWhatShowsWithNoJump") }

        var e = Ease()
        e.aim(["a": 1], at: 0)
        e.aim(["b": 1], at: 1)
        let before = e.weights(at: 1.05)
        e.aim(["c": 1], at: 1.05)
        let after = e.weights(at: 1.05)
        for id in ["a", "b", "c"] { #expect(abs((before[id] ?? 0) - (after[id] ?? 0)) < 1e-9) }
        // The same aim again changes nothing.
        let since = e.since
        e.aim(["c": 1], at: 2)
        #expect(e.since == since)
    }

    @Test func aFastGlideKeepsAtMostEightPicturesAndSumsToOne() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFastGlideKeepsAtMostEightPicturesAndSumsToOne") }

        var e = Ease()
        e.aim(["a0": 1], at: 0)
        for i in 1...40 {
            e.aim(["a\(i)": 1], at: Double(i) / 60)
            let w = e.weights(at: Double(i) / 60)
            #expect(w.count <= Ease.most + 1)
            #expect(abs(sum(w) - 1) < 0.04)
        }
        #expect(e.ids.count <= Ease.most + 1)
        #expect(!e.ids.contains(Ease.dark))
    }

    @Test func layersOverTheDarkShowTheWeightedBlend() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) layersOverTheDarkShowTheWeightedBlend") }

        // Layers drawn in order over the dark: a over dark, then b over that.
        let w = [Ease.dark: 0.2, "a": 0.3, "b": 0.5]
        let layers = Ease.opacities(w, order: ["a", "b"])
        #expect(layers.map(\.id) == ["a", "b"])
        // Shown share of each: b = its opacity; a = its opacity times what b lets through.
        let b = layers[1].opacity, a = layers[0].opacity * (1 - b), dark = (1 - layers[0].opacity) * (1 - b)
        #expect(abs(b - 0.5) < 1e-9 && abs(a - 0.3) < 1e-9 && abs(dark - 0.2) < 1e-9)
        // With no dark the first layer is opaque.
        #expect(Ease.opacities(["a": 0.4, "b": 0.6], order: ["a", "b"]).first?.opacity == 1)
    }
}
