import Foundation
import Testing
@testable import ClasifyCore

/// CLA-416 (log only): the line about the main menu's first cover after the app start.
struct FirstCoverDrawTests {
    @Test func oneLineForTheFirstOfTheMainMenusCovers() {
        var draw = FirstCoverDraw()
        #expect(draw.shown("a", at: 0) == nil)  // not started
        draw.started(["a", "b"], at: 10)
        draw.readAtStart("a", seconds: 0.012)
        draw.arrived("x", source: "network")
        #expect(draw.shown("x", at: 10.05) == nil)  // not one of the main menu's covers
        #expect(draw.shown("a", at: 10.084) == "main half: first cover drawn 84 ms after start, from disk at start (12 ms)")
        #expect(draw.shown("b", at: 10.2) == nil)  // once
    }

    @Test func aJPEGWithNoEndIsNotWhole() {
        let start = Data([0xFF, 0xD8, 0xFF, 0xE0] + [UInt8](repeating: 7, count: 3000)), end = Data([0xFF, 0xD9])
        #expect(CoverDisk.isWhole(start + end))
        #expect(CoverDisk.isWhole(start + end + Data([0, 0, 0])))  // padding after the end
        #expect(!CoverDisk.isWhole(start))
        #expect(!CoverDisk.isWhole((start + end).prefix(1500)))
        #expect(CoverDisk.isWhole(Data([0x89, 0x50, 0x4E, 0x47])))  // a PNG: the decode decides
    }

    @Test func aCoverThatLoadsLaterNamesItsSource() {
        var draw = FirstCoverDraw()
        draw.started(["a"], at: 0)
        draw.arrived("a", source: "network")
        #expect(draw.shown("a", at: 0.6) == "main half: first cover drawn 600 ms after start, from network")
    }
}
