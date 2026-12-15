import Foundation

/// CLA-341 (Jason's "sure" 12-15): one play log line that counts the library albums by the year
/// they were added (`libraryAddedDate`), and those with no date. Counts only: no names, no IDs,
/// no date finer than the year. The iPhone writes it once per app run, after the first full
/// album read, from the albums that read already holds.
public enum AlbumYears {
    /// "albums by year added: 2009 12, 2010 30, no date 7, total 49". Years go up; "no date" is
    /// left out when every album has a date.
    public static func line(_ dates: [Date?], calendar: Calendar = gregorian) -> String {
        var counts: [Int: Int] = [:]
        var noDate = 0
        for date in dates {
            guard let date else { noDate += 1; continue }
            counts[calendar.component(.year, from: date), default: 0] += 1
        }
        var parts = counts.keys.sorted().map { "\($0) \(counts[$0] ?? 0)" }
        if noDate > 0 { parts.append("no date \(noDate)") }
        parts.append("total \(dates.count)")
        return "albums by year added: " + parts.joined(separator: ", ")
    }

    /// The Gregorian calendar in the phone's time zone.
    public static var gregorian: Calendar { Calendar(identifier: .gregorian) }
}
