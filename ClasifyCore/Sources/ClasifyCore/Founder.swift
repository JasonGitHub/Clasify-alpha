import Foundation

/// #1360 (Jason's OK 22:31 JST 12-25): the founder's gold line on the iPhone About shows to
/// everyone who got the app before the cut-off. The app learns the first download date from
/// StoreKit (`AppTransaction.shared`, `originalPurchaseDate`, verified only, never `refresh()`)
/// at launch and sends `.appFirstGot`. The answer lives in memory only: nothing is stored, and
/// nothing leaves the phone.
public enum Founder {
    /// The cut-off: 2027-01-01 12:00:00 UTC (21:00 JST 1 January), when 31 December ends in every
    /// time zone (Jason, card 15:35 JST 12-26: "End of 31 Dec, any time zone"). A first download
    /// before this instant is a founder; at or after it is not.
    public static let cutoff = Date(timeIntervalSince1970: 1_798_804_800)

    /// TestFlight and development builds run in Apple's sandbox, where `originalPurchaseDate` is
    /// always 2013-08-01. True: they show the line (Jason, card 15:35 JST 12-26: "Yes, testers see
    /// it"). False would make a sandbox date count as not known.
    public static let sandboxShowsLine = true

    /// The answer for a first download date, or nil when not known (no answer yet, an error, an
    /// unverified answer, or a sandbox date when `sandboxShowsLine` is off).
    public static func decide(firstGot: Date?, sandbox: Bool, sandboxShowsLine: Bool = Founder.sandboxShowsLine) -> Bool? {
        guard let firstGot, !sandbox || sandboxShowsLine else { return nil }
        return firstGot < cutoff
    }

    /// The play log's line: fixed words, no date.
    public static func logLine(_ founder: Bool?) -> String {
        "founder: " + (founder.map { $0 ? "yes" : "no" } ?? "not known")
    }
}
