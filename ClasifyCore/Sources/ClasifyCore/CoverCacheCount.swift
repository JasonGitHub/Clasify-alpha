import Foundation
import Synchronization

/// Cover reloads field (CTO 12-19, log only, the phone): the phone's cover NSCache does not
/// report how many covers or bytes it holds, so `ArtworkLoader` counts them here: each store, each
/// removal it asks for, and each drop its NSCache delegate is told of. The "cover reloads" line
/// then says whether the covers that came back were dropped near the 80 MB limit (the cache's own
/// limit) or well under it (an iOS memory trim). Counts only: no names, no IDs.
///
/// "Dropped by the cache" counts only the drops we did not ask for: a removal we ask for
/// (`removed`, `removedAll`) forgets the cover first, so its later delegate call finds nothing. A
/// store over a kept key replaces the old cover here, whether or not NSCache tells its delegate.
/// The delegate runs on any thread, so the count sits in a `Mutex`.
public final class CoverCacheCount: Sendable {
    private struct Held {
        var byKey: [String: (object: ObjectIdentifier, cost: Int)] = [:]
        var byObject: [ObjectIdentifier: String] = [:]
        var bytes = 0
        var dropped = 0

        mutating func forget(_ key: String) -> Bool {
            guard let old = byKey.removeValue(forKey: key) else { return false }
            byObject[old.object] = nil
            bytes -= old.cost
            return true
        }
    }

    private let held = Mutex(Held())

    public init() {}

    /// The cache stored `object` under `key` with `cost`.
    public func stored(_ key: String, object: ObjectIdentifier, cost: Int) {
        held.withLock {
            _ = $0.forget(key)
            if let other = $0.byObject[object] { _ = $0.forget(other) }  // the same image under another key
            $0.byKey[key] = (object, cost)
            $0.byObject[object] = key
            $0.bytes += cost
        }
    }

    /// We asked the cache to remove `key`: call before `removeObject`.
    public func removed(_ key: String) { held.withLock { _ = $0.forget(key) } }

    /// We asked the cache to remove all: call before `removeAllObjects`.
    public func removedAll() { held.withLock { $0 = Held() } }

    /// The NSCache delegate's `willEvictObject`: a drop we did not ask for, if the cover is held.
    public func evicted(_ object: ObjectIdentifier) {
        held.withLock {
            guard let key = $0.byObject[object], $0.forget(key) else { return }
            $0.dropped += 1
        }
    }

    /// "cache 12 covers, 19.7 of 80.0 MB, 3 dropped by the cache since the last line". The
    /// drops count again from zero after each line.
    public func line(limit: Int) -> String {
        held.withLock {
            let count = $0.byKey.count
            let line = "cache \(count) cover\(count == 1 ? "" : "s"), \(Self.mb($0.bytes)) of \(Self.mb(limit)) MB, "
                + "\($0.dropped) dropped by the cache since the last line"
            $0.dropped = 0
            return line
        }
    }

    private static func mb(_ bytes: Int) -> String { String(format: "%.1f", Double(bytes) / 1_000_000) }
}
