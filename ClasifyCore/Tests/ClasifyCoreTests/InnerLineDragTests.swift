import Testing
@testable import ClasifyCore

/// #1256 (Jason's BUILD OK 00:31 JST 12-24, spec design-review/iphone-cx/sideways/drag-line.md):
/// dragging the bar's progress line moves the place in the song. Each new action (`.lineDrag`,
/// `.lineLift`, `.lineCancel`) has its tests here.
@Suite struct InnerLineDragTests {
    /// The phone on its side, album screen, song t3 (100 s) of the library at `t`, playing.
    static func playing(at t: Double = 30, isPlaying: Bool = true) -> AppState {
        var s = InnerAlbumsTests.wide()
        s.current = TrackRef(playlist: Playlist.libraryID, track: "t3")
        s.t = t
        s.isPlaying = isPlaying
        #expect(s.innerShows && s.innerBar == s.current)
        return s
    }

    static func seeks(_ effects: [Effect]) -> [Double] {
        effects.compactMap { if case .seek(let t, _) = $0 { t } else { nil } }
    }

    @Test func aDragMovesTheLineFromTheSongsPlaceByTheFingersShare() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aDragMovesTheLineFromTheSongsPlaceByTheFingersShare") }

        var s = Self.playing(at: 30)
        let fx = send(&s, .lineDrag(fraction: 0.25), now: 100)
        #expect(s.innerLineShown == 55)  // 30 s + a quarter of 100 s: no jump to the finger
        #expect(Self.seeks(fx).isEmpty && s.t == 30 && s.isPlaying)  // the music plays on
        send(&s, .lineDrag(fraction: -0.1), now: 100.1)
        #expect(s.innerLineShown == 20)  // still from 30 s, where the drag began
        send(&s, .position(31, generation: s.playGen), now: 101)  // the music goes on meanwhile
        send(&s, .lineDrag(fraction: 0), now: 101.1)
        #expect(s.innerLineShown == 30)
    }

    @Test func theLiftMovesTheMusicOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLiftMovesTheMusicOnce") }

        var s = Self.playing(at: 30)
        send(&s, .lineDrag(fraction: 0.2), .lineDrag(fraction: 0.4), now: 100)
        let fx = send(&s, .lineLift, now: 100.2)
        #expect(Self.seeks(fx) == [70] && s.t == 70)
        #expect(s.innerLineShown == nil && s.inner.line == nil && s.isPlaying)
    }

    @Test func theLineStopsAtTheStartAndOneSecondBeforeTheEnd() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLineStopsAtTheStartAndOneSecondBeforeTheEnd") }

        var s = Self.playing(at: 30)
        send(&s, .lineDrag(fraction: -2), now: 100)
        #expect(s.innerLineShown == 0)
        send(&s, .lineDrag(fraction: 3), now: 100.1)
        #expect(s.innerLineShown == 99)
        #expect(Self.seeks(send(&s, .lineLift, now: 100.2)) == [99])
    }

    /// CTO on #1257: a drag that starts at a limit (0:00, or one second before the end) keeps the
    /// line inside, past both ends, and the lift moves the music to that limit.
    @Test func aDragThatStartsAtALimitKeepsTheLineInside() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aDragThatStartsAtALimitKeepsTheLineInside") }

        for start in [0.0, 99] {
            var s = Self.playing(at: start)
            for fraction in [-3.0, -0.01, 0, 0.01, 3] {
                send(&s, .lineDrag(fraction: fraction), now: 100)
                let shown = s.innerLineShown ?? .nan
                #expect(shown >= 0 && shown <= 99, "start \(start), fraction \(fraction): \(shown)")
            }
            send(&s, .lineDrag(fraction: start == 0 ? -1 : 1), now: 100.1)  // past the limit it began at
            #expect(Self.seeks(send(&s, .lineLift, now: 100.2)) == [start] && s.t == start)
        }
    }

    @Test func pausedStaysPaused() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) pausedStaysPaused") }

        var s = Self.playing(at: 30, isPlaying: false)
        send(&s, .lineDrag(fraction: 0.1), now: 100)
        let fx = send(&s, .lineLift, now: 100.1)
        #expect(Self.seeks(fx) == [40] && s.t == 40 && !s.isPlaying)
        #expect(!fx.contains { if case .resume = $0 { true } else { false } })
    }

    @Test func aNewSongEndsTheDragWithNoMove() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aNewSongEndsTheDragWithNoMove") }

        var s = Self.playing(at: 30)
        send(&s, .lineDrag(fraction: 0.3), now: 100)
        s.current = TrackRef(playlist: Playlist.libraryID, track: "t4")
        s.t = 0
        #expect(s.innerLineShown == nil)  // the new song shows its own place
        send(&s, .lineDrag(fraction: 0.4), now: 100.1)
        #expect(s.innerLineShown == nil)  // the old drag does not take the new song
        let fx = send(&s, .lineLift, now: 100.2)
        #expect(Self.seeks(fx).isEmpty && s.t == 0 && s.inner.line == nil)
    }

    @Test func aCancelledTouchEndsTheDragWithNoMove() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aCancelledTouchEndsTheDragWithNoMove") }

        var s = Self.playing(at: 30)
        send(&s, .lineDrag(fraction: 0.3), now: 100)
        let fx = send(&s, .lineCancel, now: 100.1)
        #expect(Self.seeks(fx).isEmpty && s.t == 30 && s.inner.line == nil && s.innerLineShown == nil)
        #expect(Self.seeks(send(&s, .lineLift, now: 100.2)).isEmpty)  // a lift after it moves nothing
    }

    @Test func noDragWithNothingPlayedOrWhileAMessageShows() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noDragWithNothingPlayedOrWhileAMessageShows") }

        var none = InnerAlbumsTests.wide()
        #expect(none.current == nil)
        send(&none, .lineDrag(fraction: 0.3), now: 100)
        #expect(none.inner.line == nil && none.innerLineShown == nil)
        #expect(Self.seeks(send(&none, .lineLift, now: 100.1)).isEmpty)

        var message = Self.playing(at: 30)
        message.toast = "Offline"; message.toastUntil = 200
        #expect(message.innerToast != nil)
        send(&message, .lineDrag(fraction: 0.3), now: 100)
        #expect(message.inner.line == nil && Self.seeks(send(&message, .lineLift, now: 100.1)).isEmpty)
    }

    @Test func whileTheSongLoadsTheLineGoesBack() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) whileTheSongLoadsTheLineGoesBack") }

        var s = Self.playing(at: 30)
        send(&s, .lineDrag(fraction: 0.3), now: 100)
        s.loadPending = true  // a new load started meanwhile: the player cannot move in it yet
        let fx = send(&s, .lineLift, now: 100.1)
        #expect(Self.seeks(fx).isEmpty && s.t == 30 && s.inner.line == nil)
    }

    @Test func theDragMovesNoCoverAndFoldsNoAlbum() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theDragMovesNoCoverAndFoldsNoAlbum") }

        var s = Self.playing(at: 30)
        let before = (s.inner.middle, s.inner.open, s.inner.drag, s.inner.glide, s.inner.page)
        send(&s, .lineDrag(fraction: 0.3), .lineLift, now: 100)
        #expect(s.inner.middle == before.0 && s.inner.open == before.1 && s.inner.drag == before.2)
        #expect(s.inner.glide == before.3 && s.inner.page == before.4)
    }

    @Test func aTapWithNoDragStillOpensThePlayingAlbum() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aTapWithNoDragStillOpensThePlayingAlbum") }

        var s = Self.playing(at: 30)
        send(&s, .barSongTap, now: 100)
        #expect(s.inner.open || s.inner.glide != nil)  // as built: the bar's song goes to its album
        #expect(s.inner.line == nil)
    }

    @Test func theFingersMovesAreInputAndTheSystemsCancelIsNot() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFingersMovesAreInputAndTheSystemsCancelIsNot") }

        #expect(Action.lineDrag(fraction: 0).isUserInput && Action.lineLift.isUserInput)
        #expect(!Action.lineCancel.isUserInput)
    }

    @Test func theTouchAreaIsTheSpecs() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theTouchAreaIsTheSpecs") }

        let side = InnerMeasures.side.lineTouch, duo = InnerMeasures.duo.lineTouch
        #expect(side.left == 228 && side.top == 374 && side.width == 394 && side.height == 44)
        #expect(duo.left == 231.5 && duo.top == 596 && duo.width == 386 && duo.height == 44)
    }

    @Test func theLineTakesAFingerOnlyWhenADragCanMoveTheSong() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLineTakesAFingerOnlyWhenADragCanMoveTheSong") }

        #expect(Self.playing().innerLineCanDrag)
        #expect(!InnerAlbumsTests.wide().innerLineCanDrag)  // nothing played yet
        var message = Self.playing()
        message.toast = "Offline"; message.toastUntil = 200
        #expect(!message.innerLineCanDrag)
    }

    /// Codex on #1257: a message that comes during the drag removes the line's touch area, so no
    /// lift or cancel comes; the drag ends there, and no old place stays.
    @Test func aMessageDuringTheDragEndsItWithNoMove() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aMessageDuringTheDragEndsItWithNoMove") }

        var s = Self.playing(at: 30)
        send(&s, .lineDrag(fraction: 0.3), now: 100)
        let fx = send(&s, .offline(true), now: 100.1)
        #expect(s.innerToast != nil, "the offline message shows in the bar")
        #expect(s.inner.line == nil && s.innerLineShown == nil && Self.seeks(fx).isEmpty)
        s.toast = ""  // the message goes
        send(&s, .lineDrag(fraction: 0.1), now: 105)  // a new touch starts from the song's place
        #expect(s.innerLineShown == s.t + 10)
    }
}
