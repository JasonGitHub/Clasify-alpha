import Foundation

/// #1360 (Jason's OK 22:31 JST 12-25): the founder's gold line on the iPhone About shows to
/// everyone who got the app before the cut-off. The app learns the first download date from
/// StoreKit (`AppTransaction.shared`, `originalPurchaseDate`, verified only, never `refresh()`)
/// at launch and sends `.appFirstGot`. The answer lives in memory only: nothing is stored, and
/// nothing leaves the phone.
public enum Founder {
    /// The cut-off: 1 January 2027, 00:00 JST (2026-12-31 15:00:00 UTC). A first download before
    /// it is a founder. One constant, so Jason's choice of the instant is one line (the other
    /// choice: 2027-01-01 12:00 UTC, "anywhere on Earth").
    public static let cutoff = Date(timeIntervalSince1970: 1_798_729_200)

    /// TestFlight and development builds run in Apple's sandbox, where `originalPurchaseDate` is
    /// always 2013-08-01. True: they show the line (testers are early users). One switch, so
    /// Jason's choice is one line: false makes a sandbox date count as not known.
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
