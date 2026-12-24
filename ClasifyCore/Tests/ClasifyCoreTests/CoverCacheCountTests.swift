import Foundation
import Testing
@testable import ClasifyCore

/// Cover reloads field (CTO 12-19, log only): the count of the phone's cover NSCache, which
/// NSCache itself does not report. "Dropped by the cache" counts only the drops we did not ask for.
struct CoverCacheCountTests {
    final class Image {}

    @Test func storesAreCountedWithTheirBytes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) storesAreCountedWithTheirBytes") }

        let count = CoverCacheCount()
        let a = Image(), b = Image()
        count.stored("a", object: ObjectIdentifier(a), cost: 1_000_000)
        count.stored("b", object: ObjectIdentifier(b), cost: 500_000)
        #expect(count.line(limit: 80_000_000) == "cache 2 covers, 1.5 of 80.0 MB, 0 dropped by the cache since the last line")
    }

    @Test func aDropWeDidNotAskForIsCounted() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aDropWeDidNotAskForIsCounted") }

        let count = CoverCacheCount()
        let a = Image(), b = Image()
        count.stored("a", object: ObjectIdentifier(a), cost: 1_000_000)
        count.stored("b", object: ObjectIdentifier(b), cost: 1_000_000)
        count.evicted(ObjectIdentifier(a))
        #expect(count.line(limit: 80_000_000) == "cache 1 cover, 1.0 of 80.0 MB, 1 dropped by the cache since the last line")
        // A new line counts again from zero.
        #expect(count.line(limit: 80_000_000) == "cache 1 cover, 1.0 of 80.0 MB, 0 dropped by the cache since the last line")
    }

    @Test func aRemovalWeAskedForIsNotADrop() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aRemovalWeAskedForIsNotADrop") }

        let count = CoverCacheCount()
        let a = Image(), b = Image()
        count.stored("a", object: ObjectIdentifier(a), cost: 1_000_000)
        count.stored("b", object: ObjectIdentifier(b), cost: 1_000_000)
        count.removed("a")
        count.evicted(ObjectIdentifier(a))  // NSCache tells its delegate about removeObject too
        #expect(count.line(limit: 80_000_000) == "cache 1 cover, 1.0 of 80.0 MB, 0 dropped by the cache since the last line")
        count.removedAll()
        count.evicted(ObjectIdentifier(b))
        #expect(count.line(limit: 80_000_000) == "cache 0 covers, 0.0 of 80.0 MB, 0 dropped by the cache since the last line")
    }

    @Test func aStoreOverAKeptKeyReplacesItWithOrWithoutTheDelegateCall() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aStoreOverAKeptKeyReplacesItWithOrWithoutTheDelegateCall") }

        let count = CoverCacheCount()
        let old = Image(), new = Image()
        count.stored("a", object: ObjectIdentifier(old), cost: 1_000_000)
        count.stored("a", object: ObjectIdentifier(new), cost: 2_000_000)
        #expect(count.line(limit: 80_000_000) == "cache 1 cover, 2.0 of 80.0 MB, 0 dropped by the cache since the last line")
        count.evicted(ObjectIdentifier(old))  // the replaced image, if NSCache tells: not a drop, nothing changes
        #expect(count.line(limit: 80_000_000) == "cache 1 cover, 2.0 of 80.0 MB, 0 dropped by the cache since the last line")
        count.evicted(ObjectIdentifier(new))
        #expect(count.line(limit: 80_000_000) == "cache 0 covers, 0.0 of 80.0 MB, 1 dropped by the cache since the last line")
    }

    @Test func anUnknownOrRepeatedEvictionChangesNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anUnknownOrRepeatedEvictionChangesNothing") }

        let count = CoverCacheCount()
        let a = Image(), other = Image()
        count.stored("a", object: ObjectIdentifier(a), cost: 1_000_000)
        count.evicted(ObjectIdentifier(other))
        count.evicted(ObjectIdentifier(a))
        count.evicted(ObjectIdentifier(a))
        #expect(count.line(limit: 80_000_000) == "cache 0 covers, 0.0 of 80.0 MB, 1 dropped by the cache since the last line")
    }

    /// The NSCache delegate runs on any thread.
    @Test func evictionsFromManyThreadsAreAllCounted() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) evictionsFromManyThreadsAreAllCounted") }

        let count = CoverCacheCount()
        let images = (0..<200).map { _ in Image() }
        for (i, image) in images.enumerated() { count.stored("\(i)", object: ObjectIdentifier(image), cost: 100_000) }
        let ids = images.map(ObjectIdentifier.init)
        DispatchQueue.concurrentPerform(iterations: ids.count) { count.evicted(ids[$0]) }
        #expect(count.line(limit: 80_000_000) == "cache 0 covers, 0.0 of 80.0 MB, 200 dropped by the cache since the last line")
    }
}
