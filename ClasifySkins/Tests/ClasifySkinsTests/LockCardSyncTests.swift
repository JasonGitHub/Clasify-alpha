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

/// CLA-312 part 2 (Jason "try it" 22:18 JST 12-16, way A): a TEST of the size cause. An update the
/// app sends by itself in the background goes "small", with no inline thumbnail; every other send
/// stays "full". On the next front the full content goes once, so the watch and CarPlay get the
/// thumbnail back.
@Suite struct LockCardFormTests {
    @Test func aBackgroundSendWithNoPressGoesSmall() {
        #expect(LockCardSync.form(active: false, pressMs: nil, resend: false, coverFile: true) == .small)
        #expect(LockCardSync.form(active: false, pressMs: 60_000, resend: false, coverFile: true) == .small)
    }

    @Test func frontPressResendOrNoFileGoFull() {
        #expect(LockCardSync.form(active: true, pressMs: nil, resend: false, coverFile: true) == .full)
        #expect(LockCardSync.form(active: false, pressMs: 400, resend: false, coverFile: true) == .full)
        #expect(LockCardSync.form(active: false, pressMs: LockCardSync.pressWindowMs, resend: false, coverFile: true) == .full)
        #expect(LockCardSync.form(active: false, pressMs: nil, resend: true, coverFile: true) == .full)
        // No sharp file (not written yet): the thumbnail is the card's only cover, so it stays.
        #expect(LockCardSync.form(active: false, pressMs: nil, resend: false, coverFile: false) == .full)
    }

    @Test func aSmallSendIsSentFullOnceOnTheFront() {
        var sync = LockCardSync()
        let card = LockCardSyncTests.content(5)
        sync.front(card: card, sent: card, sentSmall: true, at: LockCardSyncTests.at)
        let first = sync.takeResend()
        #expect(first)
        let second = sync.takeResend()
        #expect(!second)
    }

    @Test func aFullSendInStepAsksNothingOnTheFront() {
        var sync = LockCardSync()
        let card = LockCardSyncTests.content(5)
        sync.front(card: card, sent: card, sentSmall: false, at: LockCardSyncTests.at)
        let resend = sync.takeResend()
        #expect(!resend)
    }

    @Test func noCardMeansNoFullResendEvenAfterASmallSend() {
        var sync = LockCardSync()
        sync.front(card: nil, sent: LockCardSyncTests.content(5), sentSmall: true, at: LockCardSyncTests.at)
        let resend = sync.takeResend()
        #expect(!resend)
    }

    @Test func smallDropsOnlyTheThumbnail() {
        let full = LockCardContent(title: "Song", artist: "Artist", album: "Album", position: 5, count: 9, playing: true,
                                   elapsed: 10, duration: 200, at: LockCardSyncTests.at, cover: Data(repeating: 7, count: 900),
                                   coverFile: "lock-cover-1.jpg")
        let small = full.small
        #expect(small.cover == nil)
        #expect(small.coverFile == full.coverFile)
        #expect(small.title == full.title && small.position == full.position && small.playing == full.playing)
    }
}
