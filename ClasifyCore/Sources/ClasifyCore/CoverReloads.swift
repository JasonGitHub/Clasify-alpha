/// CTO 12-18 (log only, plan C): at the iPhone first run's exit the same covers load again and
/// again (build 130: disk loads 11 -> 1430 in 7 s; one playlist cover every ~23 ms). Per second
/// of loads, `ArtworkLoader` counts the loads, the covers loaded more than once, and the loads of
/// a cover that arrived less than 1 s before (it was in memory and is not found now), and how many
/// of those the loader wanted to keep. Counts only: no names, no IDs. No line when nothing repeats.
public struct CoverReloads: Sendable {
    /// The length of one count, in seconds.
    public static let window = 1.0
    private var start: Double?
    private var loads = 0
    private var perCover: [String: Int] = [:]
    private var soonAgain: Set<String> = []
    private var wantedAgain: Set<String> = []
    /// Plan 2 (the phone): loads of covers the loader does not hold, by where they come from
    /// (`NotHeldAsker`), the ages of the older sets, and the pixel sizes of the large ones that landed.
    private var notHeld: [NotHeldAsker.Kind: [NotHeldAsker.Via: Int]] = [:]
    private var olderAges: (low: Double, high: Double)?
    private var sizes: [String: Int] = [:]
    /// Plan 3 PR 3 (the phone): asks of covers not in use, which the gate left in memory only,
    /// with no load, by where they come from.
    private var noLoad: [NotHeldAsker.Kind: Int] = [:]
    /// The top screen's name at the loader's last tick (`NotHeldAsker.screenName`). It stays over a new count.
    public var screen: String?

    public init() {}

    /// A load of `coverID` starts. `arrivedAt`: when it last arrived (same clock as `now`). The
    /// line of the second that ended before it, if any.
    /// `notHeld`: where a cover that is not held comes from (plan 2, the phone), nil when not asked.
    public mutating func started(_ coverID: String, now: Double, arrivedAt: Double?, wanted: Bool,
                                 notHeld ask: NotHeldAsker.Ask? = nil, via: NotHeldAsker.Via = .view) -> String? {
        let line = tick(now: now)
        if start == nil { start = now }
        if !wanted, let ask {
            notHeld[ask.kind, default: [:]][via, default: 0] += 1
            if let age = ask.age {
                let low = min(olderAges?.low ?? age, age), high = max(olderAges?.high ?? age, age)
                olderAges = (low: low, high: high)
            }
        }
        loads += 1
        perCover[coverID, default: 0] += 1
        if let arrivedAt, now - arrivedAt < Self.window {
            soonAgain.insert(coverID)
            if wanted { wantedAgain.insert(coverID) }
        }
        return line
    }

    /// Plan 3 PR 3 (the phone): a view asked for a cover that is not in use, and the gate started
    /// no load. The line of the second that ended before it, if any.
    public mutating func askedNoLoad(_ kind: NotHeldAsker.Kind, now: Double) -> String? {
        let line = tick(now: now)
        if start == nil { start = now }
        noLoad[kind, default: 0] += 1
        return line
    }

    /// The line once a second of loads is over, then a new count. Nil before, or with no repeat
    /// and no ask the gate left with no load.
    public mutating func tick(now: Double) -> String? {
        guard let start, now - start >= Self.window else { return nil }
        let repeated = perCover.values.filter { $0 > 1 }
        let line = repeated.isEmpty && soonAgain.isEmpty && noLoad.isEmpty ? nil
            : "cover reloads: \(loads) loads in \(Int(((now - start) * 1000).rounded())) ms, "
                + "\(repeated.count) cover\(repeated.count == 1 ? "" : "s") loaded more than once (most \(repeated.max() ?? 1) times), "
                + "\(soonAgain.count) loaded again within 1 s of arriving, \(wantedAgain.count) of them wanted"
                + notHeldField + noLoadField
        let lastScreen = self.screen
        self = CoverReloads()
        self.screen = lastScreen
        return line
    }

    /// A large cover that is not held landed (plan 2): where it came from, its size in pixels
    /// and bytes per pixel, and the size in its address (`NotHeldAsker.addressSize`).
    public mutating func notHeldLanded(_ kind: NotHeldAsker.Kind, width: Int, height: Int, bytesPerRow: Int, address: String) {
        let perPixel = width > 0 ? bytesPerRow / width : 0
        sizes["\(kind.words) \(width)x\(height) \(perPixel) B/px (address \(address))", default: 0] += 1
    }

    /// "; not held: main art older set 8 (view, 0.4-1.4 s ago), cover flow album 20 (view 4, line 16);
    /// top main (half); large sizes playlist cover 1200x1200 4 B/px (address none) 6", or "" when
    /// every load was held or none was asked.
    private var notHeldField: String {
        guard !notHeld.isEmpty else { return "" }
        let kinds = notHeld.sorted { $0.key < $1.key }.map { entry in
            let total = entry.value.values.reduce(0, +)
            let vias = entry.value.sorted { $0.key < $1.key }
            var parts = vias.count == 1 ? [vias[0].key.words] : vias.map { "\($0.key.words) \($0.value)" }
            if entry.key == .mainArtOlder, let ages = olderAges {
                let low = Self.seconds(ages.low), high = Self.seconds(ages.high)
                parts.append(low == high ? "\(low) s ago" : "\(low)-\(high) s ago")
            }
            return "\(entry.key.words) \(total) (" + parts.joined(separator: ", ") + ")"
        }
        var field = "; not held: " + kinds.joined(separator: ", ")
        if let screen { field += "; top " + screen }
        if !sizes.isEmpty {
            field += "; large sizes " + sizes.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
                .map { "\($0.key) \($0.value)" }.joined(separator: ", ")
        }
        return field
    }

    /// Plan 3 PR 3: "; asks with no load: 12 (cover flow album 10, other 2; top now)", or "".
    private var noLoadField: String {
        guard !noLoad.isEmpty else { return "" }
        let total = noLoad.values.reduce(0, +)
        let kinds = noLoad.sorted { $0.key < $1.key }.map { "\($0.key.words) \($0.value)" }
        return "; asks with no load: \(total) (" + kinds.joined(separator: ", ") + "; top " + (screen ?? "unknown") + ")"
    }

    private static func seconds(_ value: Double) -> String {
        let tenths = Int((value * 10).rounded())
        return "\(tenths / 10).\(tenths % 10)"
    }
}
