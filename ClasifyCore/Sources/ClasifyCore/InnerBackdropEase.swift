import Foundation

/// #1247: how the album screen's background moves from one album's picture to the next
/// (Designer 2's rule, 12-23). The colour aims at the blend by the strip's place (`target`)
/// and eases to it in about 0.25 s, however fast the strip moves, so it never changes fully in
/// one frame. If a picture it needs is not ready, it keeps aiming at the last ready blend. The
/// neutral dark (`dark`) is a part of the blend only for an album with no cover, and at the
/// first opening before any picture is ready.
///
/// Weights by album ID, summing to 1. Plain values and time in seconds, so the skin draws
/// `weights(at:)` from its frame clock and stops the clock once `settled(at:)`.
public struct InnerBackdropEase: Equatable, Sendable {
    /// The ID that stands for the neutral dark.
    public static let dark = ""
    /// The ease's time constant: 95 % of the way in 3 of them, 0.25 s.
    public static let tau = 0.25 / 3
    /// Weights below this are dropped (about 0.46 s after an album left the blend).
    public static let floor = 0.004
    /// At most this many pictures carry weight at once, so the pictures kept for it are bounded.
    public static let most = 8
    /// The ease counts as done when less than this share of the way is left (about 0.38 s):
    /// under one colour level between two album pictures.
    static let rest = 0.01

    /// The weights at `since`, and the weights aimed at.
    public private(set) var start: [String: Double] = [:]
    public private(set) var target: [String: Double] = [:]
    public private(set) var since: Double = 0

    public init() {}

    /// Nothing aimed at yet.
    public var isEmpty: Bool { target.isEmpty }

    /// The blend for the place: `album` at `1 - share` and `next` at `share` (from
    /// `InnerStripPose.background`). An album with no cover counts as the dark. If a part that
    /// shows has no picture ready, `last` (the blend aimed at before) stays; with no `last`, the dark.
    public static func target(album: String, next: String, share: Double, ready: (String) -> Bool,
                              noCover: (String) -> Bool, last: [String: Double]) -> [String: Double] {
        var out: [String: Double] = [:]
        for (id, weight) in [(album, 1 - share), (next, share)] where weight > 0 {
            if noCover(id) {
                out[dark, default: 0] += weight
            } else if ready(id) {
                out[id, default: 0] += weight
            } else {
                return last.isEmpty ? [dark: 1] : last
            }
        }
        return out.isEmpty ? (last.isEmpty ? [dark: 1] : last) : out
    }

    /// Aims at `target` from time `now`. The first aim shows it at once (the screen opens on it).
    public mutating func aim(_ target: [String: Double], at now: Double) {
        guard target != self.target else { return }
        start = isEmpty ? target : Self.trimmed(weights(at: now))
        self.target = target
        since = now
    }

    /// The weights shown at `now`: from `start` toward `target`, `tau` the time constant.
    public func weights(at now: Double) -> [String: Double] {
        let left = exp(-max(0, now - since) / Self.tau)
        guard left >= Self.rest else { return target }
        var out: [String: Double] = [:]
        for id in Set(start.keys).union(target.keys) {
            let w = (target[id] ?? 0) * (1 - left) + (start[id] ?? 0) * left
            if w >= Self.floor { out[id] = w }
        }
        return out
    }

    /// The colour no longer moves at `now`.
    public func settled(at now: Double) -> Bool { exp(-max(0, now - since) / Self.tau) < Self.rest }

    /// When the colour stops moving.
    public var settleTime: Double { since + Self.tau * log(1 / Self.rest) }

    /// The albums that carry weight now or later: their pictures must stay in memory.
    public var ids: Set<String> { Set(start.keys).union(target.keys).subtracting([Self.dark]) }

    /// At most `most` weights, the largest, summing to 1.
    static func trimmed(_ weights: [String: Double]) -> [String: Double] {
        let kept = weights.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(most)
        let sum = kept.reduce(0) { $0 + $1.value }
        guard sum > 0 else { return weights }
        return Dictionary(uniqueKeysWithValues: kept.map { ($0.key, $0.value / sum) })
    }

    /// The opacity of each layer drawn in `order` over the dark, so the layers together show
    /// the weighted blend: layer i at `w_i / (w_dark + w_0 + ... + w_i)`.
    public static func opacities(_ weights: [String: Double], order: [String]) -> [Layer] {
        var sum = weights[dark] ?? 0
        var out: [Layer] = []
        for id in order where id != dark {
            guard let w = weights[id], w > 0 else { continue }
            sum += w
            out.append(Layer(id: id, opacity: w / sum))
        }
        return out
    }

    /// One album's picture over the layers below it.
    public struct Layer: Equatable, Sendable, Identifiable {
        public let id: String
        public let opacity: Double
    }
}
