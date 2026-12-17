import ClasifyCore
import Testing

@testable import ClasifySkins

/// CLA-259: the Settings row "Artists", after Cover Flow, on Apple Music: "My Songs" (the
/// default) or "Popular". Pictures for the design review: `settings-artists-row*.png` (Mac) and
/// `phone-<phone>-settings-artists-row.png`.
extension PocketSnapshotTests {
    @Test func theArtistsRowOnTheMac() throws {
        var s = sampleState()
        s.service = .appleMusic; s.words = .appleMusic
        s.stack.append(Frame(screen: .settings))
        let rows = s.rows(for: s.top)
        let row = try #require(rows.firstIndex(of: .artistShows))
        #expect(rows[row - 1] == .coverFlowShows)
        s.coverFlowShows = .albumsOnly  // CLA-268: the shown word only
        #expect(Labels.row(.coverFlowShows, on: .settings, in: s) == Labels.RowText(label: "Cover Flow", value: "Albums Only"))
        s.coverFlowShows = .all
        #expect(Labels.row(.artistShows, on: .settings, in: s) == Labels.RowText(label: "Artists", value: "My Songs"))
        s.top.sel = row
        _ = try render(s, "settings-artists-row")
        s.artistShows = .popular
        #expect(Labels.row(.artistShows, on: .settings, in: s) == Labels.RowText(label: "Artists", value: "Popular"))
        _ = try render(s, "settings-artists-row-popular")
    }

    @Test func theArtistsRowOnThePhone() throws {
        var s = phoneLibrary()
        s.stack = [Frame(screen: .main), Frame(screen: .settings), Frame(screen: .settingsGroup(.music))]  // CLA-373
        s.top.sel = try #require(s.rows(for: s.top).firstIndex(of: .artistShows))
        for phone in Self.phones { try renderPhone(s, phone, "settings-artists-row") }
    }
}
