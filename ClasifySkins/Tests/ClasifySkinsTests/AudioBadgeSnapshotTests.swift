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


}
