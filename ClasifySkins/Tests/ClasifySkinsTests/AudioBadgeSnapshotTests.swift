import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-272: the audio quality mark under the count on the iPhone's Now Playing, and the
/// Settings row "Audio Quality". Pictures for Designer 2's MATCH:
/// `phone-<phone>-now-badge-<mark>.png`, `-now-badge-long.png`, `-now-badge-hide.png`,
/// `-settings-audio-quality.png` and `-settings-audio-quality-hide.png`.
extension PocketSnapshotTests {
    static let badgeNames: [AudioBadge: String] = [
        .lossless: "lossless", .hiResLossless: "hi-res-lossless", .dolbyAtmos: "dolby-atmos", .dolbyAudio: "dolby-audio",
    ]

    func badgeNow(_ badge: AudioBadge?) -> AppState {
        var s = phoneLibrary()
        s.stack = [Frame(screen: .main), Frame(screen: .now)]
        s.audioReport = AudioBadgeReport(badge, track: "t2")
        return s
    }

    /// Dark pixels in the mark's band: under the count, right of the cover.
    func badgeInk(_ shot: Snapshot, _ phone: Phone) -> Int {
        let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
        let m = PocketMeasures.phone
        let top = look.screen.minY + (19 + m.nowTextTops[3] + 16) * look.scale
        let bottom = look.screen.minY + (19 + m.nowTextTops[3] + 30) * look.scale
        let left = look.screen.minX + m.nowTextLeft * look.scale, right = left + 70 * look.scale
        var ink = 0
        for y in Int(top)..<Int(bottom) { for x in Int(left)..<Int(right) where shot.isDark(x, y) { ink += 1 } }
        return ink
    }

    @Test func eachAudioQualityMarkOnThePhone() throws {
        let cover = try #require(Self.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        let art = Artwork { _ in cover }
        for phone in Self.phones where phone.name != "16" {
            let none = try renderPhone(badgeNow(nil), phone, "now-badge-none", artwork: art)
            #expect(badgeInk(none, phone) == 0, "\(phone.name): no mark")
            for badge in AudioBadge.allCases {
                let shot = try renderPhone(badgeNow(badge), phone, "now-badge-\(Self.badgeNames[badge]!)", artwork: art)
                #expect(badgeInk(shot, phone) > 20, "\(phone.name) \(badge): the mark shows")
            }
            // A long title, artist and album: the mark keeps its place under the count.
            var long = badgeNow(.hiResLossless)
            for i in long.library.indices {
                for j in long.library[i].tracks.indices where long.library[i].tracks[j].id == "t2" {
                    long.library[i].tracks[j].title = "The Longest Song Title That Never Seems to End at All"
                    long.library[i].tracks[j].artist = "Hana & the Static Orchestra of the Night"
                }
            }
            try renderPhone(long, phone, "now-badge-long", artwork: art)
            // Hide: no mark, while the report stays.
            var hide = badgeNow(.dolbyAtmos)
            hide.audioQuality = false
            let hidden = try renderPhone(hide, phone, "now-badge-hide", artwork: art)
            #expect(badgeInk(hidden, phone) == 0, "\(phone.name): Hide")
        }
    }

    @Test func theAudioQualityRowOnThePhone() throws {
        var s = phoneLibrary()
        s.stack = [Frame(screen: .main), Frame(screen: .settings), Frame(screen: .settingsGroup(.music))]  // CLA-373
        let rows = s.rows(for: s.top)
        let row = try #require(rows.firstIndex(of: .audioQuality))
        #expect(row == rows.count - 1)
        s.top.sel = row
        #expect(Labels.row(.audioQuality, on: .settings, in: s) == Labels.RowText(label: "Audio Quality", value: "Show"))
        for phone in Self.phones where phone.name != "16" { try renderPhone(s, phone, "settings-audio-quality") }
        s.audioQuality = false
        #expect(Labels.row(.audioQuality, on: .settings, in: s) == Labels.RowText(label: "Audio Quality", value: "Hide"))
        for phone in Self.phones where phone.name != "16" { try renderPhone(s, phone, "settings-audio-quality-hide") }
    }
}
