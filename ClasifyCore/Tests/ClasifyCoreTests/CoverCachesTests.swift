import Foundation
import Testing
@testable import ClasifyCore

/// Cover memory way B (CTO 12-20; Jason's 150 log: "cache 45 covers, 78.7 of 80.0 MB, 284
/// dropped" after a spin over 156 covers): on the phone, small covers and large covers are kept
/// in two caches, so the large covers of a spin no longer push out the small ones.
@MainActor struct CoverCachesTests {
    final class Image {}

    /// 640 px: about 1.75 MB decoded (the log's 78.7 MB / 45 covers); 300 px: 0.36 MB.
    static let largeCost = 1_750_000, smallCost = 360_000

    @Test func theSizeRule() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSizeRule") }

        #expect(!CoverMemory.isLarge(width: 300, height: 300))
        #expect(!CoverMemory.isLarge(width: 400, height: 400))
        #expect(CoverMemory.isLarge(width: 401, height: 300))
        #expect(CoverMemory.isLarge(width: 640, height: 640))
    }

    /// The 150 log's spin: 156 albums, each with its large and its small cover. Every small
    /// cover stays; the large cache stays at its own limit.
    @Test func aSpinOverManyAlbumsKeepsEverySmallCover() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSpinOverManyAlbumsKeepsEverySmallCover") }

        let caches = CoverCaches<Image>(phone: true)
        var smalls: [Image] = []
        for i in 0..<156 {
            let large = Image(), small = Image()
            smalls.append(small)
            caches.store(large, key: "L\(i)", width: 640, height: 640, cost: Self.largeCost)
            caches.store(small, key: "S\(i)", width: 300, height: 300, cost: Self.smallCost)
        }
        for i in 0..<156 { #expect(caches.object("S\(i)") === smalls[i]) }
        let line = caches.line()
        #expect(line.hasPrefix("small cache 156 covers, 56.2 of 80.0 MB, 0 dropped; large cache "))
        let large = caches.largeCount
        #expect(large.bytes <= CoverMemory.phoneLargeBytes)
        #expect(large.covers >= 5)  // the 5 near the middle fit
    }

    @Test func theLineShowsBothCachesAndCountsDropsPerLine() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLineShowsBothCachesAndCountsDropsPerLine") }

        let caches = CoverCaches<Image>(phone: true)
        let held = (0..<3).map { _ in Image() }
        caches.store(held[0], key: "S", width: 300, height: 300, cost: Self.smallCost)
        caches.store(held[1], key: "L", width: 640, height: 640, cost: Self.largeCost)
        #expect(caches.line() == "small cache 1 cover, 0.4 of 80.0 MB, 0 dropped; large cache 1 cover, 1.8 of 20.0 MB, 0 dropped (since the last line)")
    }

    /// A key stored again at the other size moves; that is not a drop.
    @Test func aKeyThatChangesSizeMovesWithNoDrop() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aKeyThatChangesSizeMovesWithNoDrop") }

        let caches = CoverCaches<Image>(phone: true)
        let small = Image(), large = Image()
        caches.store(small, key: "A", width: 300, height: 300, cost: Self.smallCost)
        caches.store(large, key: "A", width: 640, height: 640, cost: Self.largeCost)
        #expect(caches.object("A") === large)
        #expect(caches.line() == "small cache 0 covers, 0.0 of 80.0 MB, 0 dropped; large cache 1 cover, 1.8 of 20.0 MB, 0 dropped (since the last line)")
    }

    /// The Mac: one cache of 50 covers, as before, whatever the size.
    @Test func theMacKeepsOneCacheOf50() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacKeepsOneCacheOf50") }

        let caches = CoverCaches<Image>(phone: false)
        let images = (0..<3).map { _ in Image() }
        for (i, image) in images.enumerated() { caches.store(image, key: "\(i)", width: 640, height: 640, cost: Self.largeCost) }
        #expect(!caches.split)
        #expect(caches.small.countLimit == 50)
        #expect(caches.small.totalCostLimit == 0)
        for (i, image) in images.enumerated() { #expect(caches.object("\(i)") === image) }
    }
}
