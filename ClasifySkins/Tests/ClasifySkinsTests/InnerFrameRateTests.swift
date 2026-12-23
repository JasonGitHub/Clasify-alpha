import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1241: the album screen (the Duo's inner display, an iPhone on its side) asks for the same
/// fast frame rate as the front Cover Flow (`FrameRateRequests`, the phone's `PhoneFrameRate`)
/// while its strip is dragged or glides and while its album opens, closes or is swiped, and asks
/// for nothing at rest. These tests draw the real `InnerAlbumScreen` in a window with the phone's
/// request, with Reduce Motion off (the CI Mac has it on), and read what the request asks.
@MainActor @Suite(.serialized) struct InnerFrameRateTests {
    final class Model: ObservableObject {
        @Published var state: AppState
        init(state: AppState) { self.state = state }
    }

    struct Scene: View {
        @ObservedObject var model: Model
        let requests: FrameRateRequests
        var body: some View {
            InnerAlbumScreen(state: model.state)
                .environment(\.frameRateRequests, requests)
                .environment(\.artwork, InnerAlbumScreenSnapshotTests.art)
                .environment(\.reduceMotionOverride, false)
                .frame(width: InnerAlbumScreenSnapshotTests.duo.width, height: InnerAlbumScreenSnapshotTests.duo.height)
        }
    }

    /// The album screen in a window, on the app's clock (the reducer's `now` is the wall clock,
    /// as `InnerAlbumScreen` reads it).
    @MainActor final class Rig {
        let model: Model
        let requests = FrameRateRequests(enabled: true, now: { CACurrentMediaTime() })
        let window: NSWindow

        init(_ state: AppState) {
            model = Model(state: state)
            window = NSWindow(contentRect: CGRect(origin: CGPoint(x: 100, y: 100), size: InnerAlbumScreenSnapshotTests.duo),
                              styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: Scene(model: model, requests: requests))
            window.orderFrontRegardless()
        }

        func close() {
            window.orderOut(nil)
            window.close()
        }

        /// The request asks for the fast rate now.
        var asks: Bool { requests.request.wanted(at: CACurrentMediaTime(), gliding: false) }

        func send(_ action: Action) {
            var s = model.state
            _ = reduce(&s, action, InnerFrameRateTests.live)
            model.state = s
        }
    }

    static var now: Double { Date.timeIntervalSinceReferenceDate }
    static let live = Dependencies(now: { Date.timeIntervalSinceReferenceDate }, random: { _ in 0 })

    /// Nine albums on the wide screen, album 4 in the middle and at rest (its glide from a tap
    /// 3 s ago has ended).
    static func resting() -> AppState {
        var s = InnerAlbumScreenSnapshotTests.albums()
        let before = Dependencies(now: { Date.timeIntervalSinceReferenceDate - 3 }, random: { _ in 0 })
        _ = reduce(&s, .screenShape(.wide), before)
        _ = reduce(&s, .flowTap(index: 4), before)
        return s
    }

    static func wait(_ seconds: Double) async throws { try await BrightnessFadeTests.wait(seconds) }

    @Test func atRestNothingIsAsked() async throws {
        let rig = Rig(Self.resting())
        defer { rig.close() }
        try await Self.wait(0.3)
        #expect(!rig.asks, "the resting album screen asks for the fast rate")
    }

    @Test func theStripsGlideAsksUntilItRests() async throws {
        let rig = Rig(Self.resting())
        defer { rig.close() }
        try await Self.wait(0.2)
        rig.send(.flowTap(index: 6))  // a side cover: the strip glides to it
        let glide = try #require(rig.model.state.inner.glide)
        try await Self.wait(0.05)
        #expect(rig.asks, "the strip glides and nothing is asked")
        let rest = InnerAlbumScreen.restTime(glide) - Self.now
        try await Self.wait(max(rest, 0) + 0.2)
        #expect(!rig.asks, "still asked after the glide rested")
    }

    @Test func theOpenAndTheCloseAskUntilTheyRest() async throws {
        let rig = Rig(Self.resting())
        defer { rig.close() }
        try await Self.wait(0.2)
        rig.send(.flowTap(index: 4))  // the middle album opens
        let open = try #require(rig.model.state.inner.move)
        try await Self.wait(0.05)
        #expect(rig.asks, "the album opens and nothing is asked")
        try await Self.wait(max(InnerAlbumScreen.restTime(open) - Self.now, 0) + 0.2)
        #expect(!rig.asks, "still asked after the open rested")
        rig.send(.albumClose)
        let close = try #require(rig.model.state.inner.move)
        try await Self.wait(0.05)
        #expect(rig.asks, "the album closes and nothing is asked")
        try await Self.wait(max(InnerAlbumScreen.restTime(close) - Self.now, 0) + 0.2)
        #expect(!rig.asks, "still asked after the close rested")
    }

    @Test func aFingerOnTheStripOrThePageAsksWhileItMoves() async throws {
        let rig = Rig(Self.resting())
        defer { rig.close() }
        try await Self.wait(0.2)
        for i in 1...5 {  // a slow drag, a move each 50 ms
            rig.send(.flowDrag(travel: -0.1 * Double(i)))
            try await Self.wait(0.05)
            #expect(rig.asks, "move \(i): the finger drags the strip and nothing is asked")
        }
        try await Self.wait(0.5)  // the finger holds still: nothing moves
        #expect(!rig.asks, "still asked with the finger held still")
        rig.send(.flowLift(velocity: 0))
        try await Self.wait(2)
        // The page: open, then a finger swipes it.
        rig.send(.flowTap(index: rig.model.state.innerIndex))
        try await Self.wait(max(InnerAlbumScreen.restTime(try #require(rig.model.state.inner.move)) - Self.now, 0) + 0.2)
        rig.send(.pageDrag(progress: 0.8))
        try await Self.wait(0.05)
        #expect(rig.asks, "the finger swipes the page and nothing is asked")
    }
}
