import Foundation

/// Cover memory way B (CTO 12-20; Jason's 150 log after a spin over 156 covers: "cache 45
/// covers, 78.7 of 80.0 MB, 284 dropped", so the 80 MB held only large covers and the small ring
/// covers loaded again): the cover loader's decoded covers. On the phone, two caches split by
/// decoded size (`CoverMemory.isLarge`): the small covers keep the 80 MB (about 220 covers), the
/// large ones get their own 20 MB. Each counts its covers, bytes and the drops we did not ask
/// for (`CoverCacheCount`) for the reloads line. The Mac keeps one cache of 50 covers, as before.
/// The loader's `kept` covers (wanted ones) are held outside these caches, as before.
@MainActor public final class CoverCaches<Image: AnyObject> {
    public let small = NSCache<NSString, Image>()
    public let large: NSCache<NSString, Image>?
    private let smallWatch = CoverCacheWatch()
    private let largeWatch = CoverCacheWatch()

    /// Two caches (the phone).
    public var split: Bool { large != nil }

    public init(phone: Bool) {
        let limits = CoverMemory.limits(phone: phone)
        small.countLimit = limits.count
        small.totalCostLimit = limits.bytes
        guard phone else { large = nil; return }
        let large = NSCache<NSString, Image>()
        large.totalCostLimit = CoverMemory.phoneLargeBytes
        self.large = large
        small.delegate = smallWatch
        large.delegate = largeWatch
    }

    /// The cover in either cache.
    public func object(_ key: String) -> Image? {
        small.object(forKey: key as NSString) ?? large?.object(forKey: key as NSString)
    }

    /// Stores a decoded cover of `width` x `height` pixels in its cache. Counted before the store,
    /// so a cover the store pushes out is known. A key that was in the other cache leaves it (asked
    /// for, so not a drop).
    public func store(_ image: Image, key: String, width: Int, height: Int, cost: Int) {
        guard let large else { return small.setObject(image, forKey: key as NSString, cost: cost) }
        let toLarge = CoverMemory.isLarge(width: width, height: height)
        let (to, toWatch, other, otherWatch) = toLarge ? (large, largeWatch, small, smallWatch) : (small, smallWatch, large, largeWatch)
        if other.object(forKey: key as NSString) != nil {
            otherWatch.count.removed(key)
            other.removeObject(forKey: key as NSString)
        }
        toWatch.count.stored(key, object: ObjectIdentifier(image), cost: cost)
        to.setObject(image, forKey: key as NSString, cost: cost)
    }

    /// The large cache's covers and bytes now (the phone).
    public var largeCount: (covers: Int, bytes: Int) { largeWatch.count.now }

    /// For the reloads line: "small cache 120 covers, 43.2 of 80.0 MB, 0 dropped; large cache
    /// 11 covers, 19.3 of 20.0 MB, 145 dropped (since the last line)". The drops count again
    /// from zero after it.
    public func line() -> String {
        "small cache " + smallWatch.count.summary(limit: small.totalCostLimit)
            + "; large cache " + largeWatch.count.summary(limit: large?.totalCostLimit ?? 0) + " (since the last line)"
    }
}
