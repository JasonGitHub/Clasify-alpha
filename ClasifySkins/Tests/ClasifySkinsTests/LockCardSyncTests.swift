import Foundation
import Testing

@testable import ClasifySkins

/// CLA-312 (build 110 log, 17:06:27 JST 12-16: "on front: card 9 of 9, app 5 of 9"): an update
/// sent in the background can be dropped by iOS, and the app then never sent again, because what
/// it last sent already held the new song. On the front, a card that is behind what the app last
/// sent gets one new send.
@Suite struct LockCardSyncTests {
    static let at = Date(timeIntervalSinceReferenceDate: 800_000_000)

    static func content(_ position: Int, playing: Bool = true, elapsed: Double = 10) -> LockCardContent {
        LockCardContent(title: "Song \(position)", artist: "Artist", album: "Album", position: position, count: 9,
                        playing: playing, elapsed: elapsed, duration: 200, at: at, cover: nil, coverFile: "lock-cover-1.jpg")
    }






}
