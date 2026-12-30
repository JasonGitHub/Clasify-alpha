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
@MainActor @Suite(.serialized, .windowTurn) struct InnerFrameRateTests {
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
        let reads = TestWindow.Reads()

        init(_ state: AppState) {
            model = Model(state: state)
            window = TestWindow.open(size: InnerAlbumScreenSnapshotTests.duo, Scene(model: model, requests: requests))
        }

        func close() {
            reads.print("inner frame rate")
            window.orderOut(nil)
            window.close()
        }

        /// The request asks for the fast rate now.
        var asks: Bool {
            reads.record(window)
            return requests.request.wanted(at: CACurrentMediaTime(), gliding: false)
        }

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




    /// Sends `action`, waits (at most 2 s) until the screen has asked again, and gives the time
    /// it was sent and the new end of the ask, both on the display link's clock. Exact: it reads
    /// the ask the screen set, not the clock after a sleep (a busy CI Mac can sleep past the
    /// finger's 0.2 s; Builder 4's run 51333928835 failed so).
    func ask(_ rig: Rig, _ action: Action) async throws -> (sent: Double, until: Double) {
        let old = rig.requests.request.innerUntil
        let sent = CACurrentMediaTime()
        rig.send(action)
        var waited = 0.0
        while rig.requests.request.innerUntil == old && waited < 2 { try await Self.wait(0.01); waited += 0.01 }
        let until = try #require(rig.requests.request.innerUntil, "no ask after \(action)")
        #expect(until != old, "the screen did not ask again after \(action)")
        return (sent, until)
    }

}
