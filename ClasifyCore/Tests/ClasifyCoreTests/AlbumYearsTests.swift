import Foundation
import Testing
@testable import ClasifyCore

/// CLA-341: the "albums by year added" play log line.
@Suite struct AlbumYearsTests {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func date(_ year: Int, _ month: Int = 6) -> Date {
        utc.date(from: DateComponents(year: year, month: month, day: 15))!
    }

    @Test func countsAlbumsPerYearInOrderWithNoDateAndTotal() {
        let dates: [Date?] = [date(2010), nil, date(2009), date(2010, 1), date(2010, 12), nil]
        #expect(AlbumYears.line(dates, calendar: utc)
            == "albums by year added: 2009 1, 2010 3, no date 2, total 6")
    }

    @Test func leavesOutNoDateWhenEveryAlbumHasOne() {
        #expect(AlbumYears.line([date(2024), date(2021)], calendar: utc)
            == "albums by year added: 2021 1, 2024 1, total 2")
    }

    @Test func anEmptyLibraryGivesTotalZero() {
        #expect(AlbumYears.line([], calendar: utc) == "albums by year added: total 0")
    }

    @Test func onlyNoDateAlbums() {
        #expect(AlbumYears.line([nil, nil], calendar: utc) == "albums by year added: no date 2, total 2")
    }
}
