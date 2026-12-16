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

    @Test func aCardBehindADroppedUpdateIsSentAgainOnce() {
        var sync = LockCardSync()
        sync.front(card: Self.content(9), sent: Self.content(5), at: Self.at)
        let resend1 = sync.takeResend()
        #expect(resend1)
        let resend2 = sync.takeResend()
        #expect(!resend2)  // one send for each front; then the normal rule
    }

    @Test func aCardEqualToWhatWasSentIsNotSentAgain() {
        var sync = LockCardSync()
        sync.front(card: Self.content(5), sent: Self.content(5), at: Self.at)
        let resend3 = sync.takeResend()
        #expect(!resend3)
        // The time ran on by itself on the card: still the same.
        sync.front(card: Self.content(5), sent: Self.content(5), at: Self.at.addingTimeInterval(30))
        let resend4 = sync.takeResend()
        #expect(!resend4)
    }

    @Test func noCardOrNothingSentGivesNoResend() {
        var sync = LockCardSync()
        sync.front(card: nil, sent: Self.content(5), at: Self.at)
        let resend5 = sync.takeResend()
        #expect(!resend5)
        sync.front(card: Self.content(5), sent: nil, at: Self.at)
        let resend6 = sync.takeResend()
        #expect(!resend6)
    }

    @Test func aDroppedPauseIsBehindToo() {
        var sync = LockCardSync()
        sync.front(card: Self.content(5, playing: true), sent: Self.content(5, playing: false), at: Self.at)
        let resend7 = sync.takeResend()
        #expect(resend7)
    }

    @Test func aLaterFrontWithTheCardInStepAsksNothing() {
        var sync = LockCardSync()
        sync.front(card: Self.content(9), sent: Self.content(5), at: Self.at)
        sync.front(card: Self.content(5), sent: Self.content(5), at: Self.at)  // the resend landed before it was taken
        let resend8 = sync.takeResend()
        #expect(!resend8)
    }

    @Test func differsIsTheCardsOwnRule() {
        #expect(!LockCardContent.differs(Self.content(5), Self.content(5), at: Self.at))
        #expect(LockCardContent.differs(Self.content(5), Self.content(6), at: Self.at))
        #expect(LockCardContent.differs(Self.content(5, elapsed: 10), Self.content(5, elapsed: 20), at: Self.at))
    }
}
